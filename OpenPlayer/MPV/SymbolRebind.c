#include "SymbolRebind.h"

#include <mach/mach.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
#include <stdint.h>
#include <string.h>

static bool rebind(const struct mach_header_64 *header, intptr_t slide, const char *symbol,
                   const void *replacement) {
    const struct segment_command_64 *linkedit = NULL;
    const struct symtab_command *symtab = NULL;
    const struct dysymtab_command *dysymtab = NULL;
    const struct load_command *command = (const void *)(header + 1);
    for (uint32_t i = 0; i < header->ncmds; i++, command = (const void *)((const char *)command + command->cmdsize)) {
        if (command->cmd == LC_SEGMENT_64 && !strcmp(((const struct segment_command_64 *)command)->segname, SEG_LINKEDIT))
            linkedit = (const void *)command;
        else if (command->cmd == LC_SYMTAB) symtab = (const void *)command;
        else if (command->cmd == LC_DYSYMTAB) dysymtab = (const void *)command;
    }
    if (!linkedit || !symtab || !dysymtab) return false;

    const char *base = (const char *)(slide + linkedit->vmaddr - linkedit->fileoff);
    const struct nlist_64 *symbols = (const void *)(base + symtab->symoff);
    const char *strings = base + symtab->stroff;
    const uint32_t *indirect = (const void *)(base + dysymtab->indirectsymoff);

    bool found = false;
    command = (const void *)(header + 1);
    for (uint32_t i = 0; i < header->ncmds; i++, command = (const void *)((const char *)command + command->cmdsize)) {
        if (command->cmd != LC_SEGMENT_64) continue;
        const struct segment_command_64 *segment = (const void *)command;
        const struct section_64 *section = (const void *)(segment + 1);
        for (uint32_t s = 0; s < segment->nsects; s++, section++) {
            uint32_t type = section->flags & SECTION_TYPE;
            if (type != S_LAZY_SYMBOL_POINTERS && type != S_NON_LAZY_SYMBOL_POINTERS) continue;
            void **slots = (void **)(slide + section->addr);
            for (uint64_t k = 0; k < section->size / sizeof(void *); k++) {
                uint32_t index = indirect[section->reserved1 + k];
                if (index & (INDIRECT_SYMBOL_LOCAL | INDIRECT_SYMBOL_ABS) || index >= symtab->nsyms) continue;
                const char *name = strings + symbols[index].n_un.n_strx;
                if (name[0] != '_' || strcmp(name + 1, symbol)) continue;

                // Pointers can live in memory dyld made read-only after loading.
                vm_address_t address = (vm_address_t)&slots[k];
                if (vm_protect(mach_task_self(), address, sizeof(void *), false,
                               VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) != KERN_SUCCESS) continue;
                slots[k] = (void *)replacement;
                if (!strcmp(segment->segname, "__DATA_CONST"))
                    vm_protect(mach_task_self(), address, sizeof(void *), false, VM_PROT_READ);
                found = true;
            }
        }
    }
    return found;
}

bool op_rebind_import(const char *image, const char *symbol, const void *replacement) {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *path = _dyld_get_image_name(i);
        const char *file = path ? strrchr(path, '/') : NULL;
        if (!file || strcmp(file + 1, image)) continue;
        return rebind((const struct mach_header_64 *)_dyld_get_image_header(i), _dyld_get_image_vmaddr_slide(i),
                      symbol, replacement);
    }
    return false;
}
