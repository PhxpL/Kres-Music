// Temporary: finds a compiler bug where an async function writes past the memory it was given.
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <execinfo.h>
extern void *swift_task_alloc(size_t);
extern void swift_task_dealloc(void *);
static void where(void *a) {
    Dl_info d;
    if (dladdr(a, &d)) fprintf(stderr, "   %s + %ld\n", d.dli_sname ? d.dli_sname : "?", (long)((char *)a - (char *)d.dli_saddr));
}
static void *my_alloc(size_t n) {
    size_t m = (n + 15) & ~15ul;
    char *p = swift_task_alloc(m + 32 + 128);
    ((size_t *)p)[0] = n; ((void **)p)[1] = __builtin_return_address(0); ((size_t *)p)[2] = 0xFEEDFACE;
    memset(p + 32 + n, 0xAB, m - n + 128);
    return p + 32;
}
static void my_dealloc(void *v) {
    char *p = (char *)v - 32;
    if (((size_t *)p)[2] != 0xFEEDFACE) { fprintf(stderr, "HEADER LOST, freed by\n"); where(__builtin_return_address(0)); swift_task_dealloc(p); return; }
    size_t n = ((size_t *)p)[0], m = (n + 15) & ~15ul;
    unsigned char *c = (unsigned char *)v + n;
    for (size_t i = 0; i < m - n + 128; i++) if (c[i] != 0xAB) {
        fprintf(stderr, "OVERFLOW of %zu bytes at +%zu, asked for by\n", n, i);
        where(((void **)p)[1]); fprintf(stderr, "  freed by\n"); where(__builtin_return_address(0)); break;
    }
    swift_task_dealloc(p);
}
__attribute__((used, section("__DATA,__interpose"))) static struct { const void *a, *b; } pairs[] = {
    {(const void *)my_alloc, (const void *)swift_task_alloc}, {(const void *)my_dealloc, (const void *)swift_task_dealloc}};
