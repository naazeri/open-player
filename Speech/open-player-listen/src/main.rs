//! Speech recognition for Open Player's subtitles. The player starts this program only while it makes
//! subtitles, so the model's memory is gone afterwards and a crash here can't take playback down.
//!
//!   open-player-listen MODELS_FOLDER auto|fa|en
//!
//! stdin:  sections of sound, 16 kHz mono 32-bit float little-endian. A section is a series of blocks,
//!         each a u32 with its number of samples and then the samples; a 0 ends the section.
//! stdout: JSON lines. {"ready":true} once, {"language":"fa"} when known, and for every section any number of
//!         {"words":[{"text","start","end","join"}]} (seconds from the section's start) and {"done":true}.
//!         {"unsupported":"de"} ends the program: speech in a language the model doesn't have.

use serde_json::{json, Value};
use std::io::{self, BufReader, Read, Write};
use std::path::Path;
use tinyasr::{lid, Files, Models, Transcription, Word};

const RATE: usize = 16_000;
/// How sure the detection has to be before it turns a file away.
const SURE: f32 = 0.6;

fn main() {
    if let Err(message) = run() {
        eprintln!("open-player-listen: {message}");
        std::process::exit(1)
    }
}

fn run() -> Result<(), String> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let [folder, language] = args.as_slice() else { return Err("usage: open-player-listen MODELS_FOLDER auto|fa|en".into()) };
    let folder = Path::new(folder);
    // A quarter of the cores: all the fast ones would make a 4K film drop frames.
    let threads = std::thread::available_parallelism().map_or(2, |n| (n.get() / 4).clamp(1, 4));

    let vad = unzipped(folder, "silero_vad.onnx.gz")?;
    let mut models = Models::load(Files { asr: &unzipped(folder, "en-fa.tzf.gz")?, vad: &vad })?;
    models.set_threads(threads);
    models.set_para(Some(&unzipped(folder, "tinypar.tpar.gz")?))?;
    let mut detector = None;
    if language == "auto" {
        let mut model = lid::Model::from_bytes(&unzipped(folder, "tinylid.bin.gz")?)?;
        model.set_vad(&vad)?;
        model.set_threads(threads);
        detector = Some(model);
    }
    let mut language = (language != "auto").then(|| language.clone());
    say(json!({ "ready": true }))?;

    let mut input = io::stdin().lock();
    while let Some(sound) = section(&mut input)? {
        if language.is_none() {
            match detector.as_ref().and_then(|d| detect(d, &models.langs(), &sound)) {
                Some(Ok(code)) => {
                    say(json!({ "language": code }))?;
                    language = Some(code);
                    detector = None;
                }
                Some(Err(other)) => return say(json!({ "unsupported": other })),
                None => {} // no speech yet: the next section may tell
            }
        }
        if let Some(language) = &language { recognize(&models, language, &sound)? }
        say(json!({ "done": true }))?;
    }
    Ok(())
}

fn unzipped(folder: &Path, name: &str) -> Result<Vec<u8>, String> {
    let error = |e: io::Error| format!("{name}: {e}");
    let mut bytes = Vec::new();
    let file = std::fs::File::open(folder.join(name)).map_err(error)?;
    flate2::read::GzDecoder::new(BufReader::new(file)).read_to_end(&mut bytes).map_err(error)?;
    Ok(bytes)
}

/// None at the end of the input. A section cut off by it is dropped: the player has stopped.
fn section(input: &mut impl Read) -> Result<Option<Vec<f32>>, String> {
    let mut sound = Vec::new();
    loop {
        let mut count = [0u8; 4];
        if input.read_exact(&mut count).is_err() { return Ok(None) }
        let count = u32::from_le_bytes(count) as usize;
        if count == 0 { return Ok(Some(sound)) }
        if count > 60 * RATE { return Err("block too long".into()) }
        let mut bytes = vec![0u8; count * 4];
        if input.read_exact(&mut bytes).is_err() { return Ok(None) }
        sound.extend(bytes.chunks_exact(4).map(|b| f32::from_le_bytes([b[0], b[1], b[2], b[3]])));
    }
}

/// The language of the first two minutes with speech: one the model has, or Err with what it is instead.
fn detect(detector: &lid::Model, known: &[&str], sound: &[f32]) -> Option<Result<String, String>> {
    let speech = detector.speech(&sound[..sound.len().min(120 * RATE)]).filter(|s| s.len() > RATE)?;
    let chances = detector.predict_parallel(&speech, lid::Mode::Exact);
    let chance = |code: &str| detector.languages().iter().position(|l| l == code).and_then(|i| chances.get(i)).copied().unwrap_or(0.0);
    let (best, sure) = chances.iter().enumerate().max_by(|a, b| a.1.total_cmp(b.1))?;
    let best = detector.languages()[best].to_string();
    if !known.contains(&best.as_str()) && *sure > SURE { return Some(Err(best)) }
    known.iter().max_by(|a, b| chance(a).total_cmp(&chance(b))).map(|code| Ok(code.to_string()))
}

fn recognize(models: &Models, language: &str, sound: &[f32]) -> Result<(), String> {
    let mut job = Transcription::new(models, language, tinyasr::DEFAULT_BEAM)?;
    for part in sound.chunks(30 * RATE) {
        job.push(part);
        while let Some(piece) = job.next() { report(&piece)? }
    }
    job.finish();
    while let Some(piece) = job.next() { report(&piece)? }
    Ok(())
}

fn report(words: &[Word]) -> Result<(), String> {
    if words.is_empty() { return Ok(()) }
    say(json!({ "words": words.iter()
        .map(|w| json!({ "text": w.text, "start": w.start, "end": w.end, "join": w.join })).collect::<Vec<Value>>() }))
}

fn say(line: Value) -> Result<(), String> {
    let mut out = io::stdout().lock();
    writeln!(out, "{line}").and_then(|_| out.flush()).map_err(|e| e.to_string())
}
