#include <stdbool.h>

/// Makes calls from the loaded library `image` (file name) to the imported C function `symbol`
/// go to `replacement`. Returns false, changing nothing, when the library or import isn't found.
bool op_rebind_import(const char *image, const char *symbol, const void *replacement);
