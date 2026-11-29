/* cli.c — gpu-v2-spec v0.25 §§2,4,5: sparse DDR/APB replay and target export.
 * Binary file layout is described in README.md. No clock domain.
 */
#include "gpu2_emu.h"
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

static void die(const char *message) { perror(message); exit(1); }
static FILE *open_file(const char *path, const char *mode)
{ FILE *f = fopen(path,mode); if (!f) die(path); return f; }
static uint32_t get(FILE *f)
{
    uint8_t b[4];
    if (fread(b,1,4,f) != 4) die("input word");
    return (uint32_t)b[0] | (uint32_t)b[1]<<8 | (uint32_t)b[2]<<16 | (uint32_t)b[3]<<24;
}
static void put(FILE *f, uint32_t v)
{
    uint8_t b[4] = {(uint8_t)v,(uint8_t)(v>>8),(uint8_t)(v>>16),(uint8_t)(v>>24)};
    if (fwrite(b,1,4,f) != 4) die("output word");
}
static uint32_t load(uint8_t *ddr, uint32_t a)
{ return (uint32_t)ddr[a] | (uint32_t)ddr[a+1]<<8 | (uint32_t)ddr[a+2]<<16 |
         (uint32_t)ddr[a+3]<<24; }
static void region(FILE *f, uint8_t *ddr, uint32_t a, uint32_t size)
{
    put(f,a); put(f,size);
    if (fwrite(ddr+a,1,size,f) != size) die("target output");
}
static void export_target(FILE *f, uint8_t *ddr, uint32_t a)
{
    uint32_t w[8];
    for (int i = 0; i < 8; ++i) w[i] = load(ddr,a+4*i);
    unsigned width = w[5]&4095, height = w[5]>>12&4095;
    int rgba = !!(w[5] & (1<<24)), packed = !!(w[5] & (1<<25));
    put(f,height*3);
    for (unsigned y = 0; y < height; ++y) {
        region(f,ddr,w[0]+y*(w[3]&65535),width*(rgba ? 4 : 2));
        region(f,ddr,w[1]+y*(w[4]&65535),width*(packed ? 4 : 2));
        if (packed) {
            put(f,w[1]+y*(w[4]&65535)+3); put(f,width);
            for (unsigned x = 0; x < width; ++x)
                if (fputc(ddr[w[1]+y*(w[4]&65535)+4*x+3],f) == EOF) die("S output");
        } else region(f,ddr,w[2]+y*(w[4]>>16),width);
    }
}
static void registers(FILE *f, struct gpu2_emu *g)
{
    for (uint32_t a = 0; a <= 0x110; a += 4) put(f,gpu2_emu_read(g,a));
    put(f,(uint32_t)gpu2_emu_irq(g));
}
int main(int argc, char **argv)
{
    if (argc != 4) {
        fprintf(stderr,"usage: %s DDR.segments ACTIONS.bin RESULT.bin\n",argv[0]); return 1;
    }
    FILE *in = open_file(argv[1],"rb");
    uint32_t size = get(in), segments = get(in);
    uint8_t *ddr = calloc(size,1);
    if (!ddr) die("DDR allocation");
    for (uint32_t i = 0; i < segments; ++i) {
        uint32_t a = get(in), n = get(in);
        if ((uint64_t)a+n > size) { fprintf(stderr,"DDR segment outside allocation\n"); return 1; }
        if (fread(ddr+a,1,n,in) != n) die("DDR segment");
    }
    fclose(in);
    struct gpu2_emu *g = gpu2_emu_create(ddr,size);
    if (!g) die("GPU allocation");
    in = open_file(argv[2],"rb");
    FILE *out = open_file(argv[3],"wb");
    uint32_t count = get(in);
    put(out,count);
    for (uint32_t i = 0; i < count; ++i) {
        uint32_t op = get(in), a = get(in), v = get(in);
        put(out,op);
        if (op == 0) gpu2_emu_write(g,a,v);
        else if (op == 1) gpu2_emu_run(g);
        else if (op == 2) export_target(out,ddr,a);
        else if (op == 3) region(out,ddr,a,v);
        else { fprintf(stderr,"unknown replay action %u\n",op); return 1; }
        registers(out,g);
    }
    if (fclose(in) || fclose(out)) die("close replay");
    gpu2_emu_destroy(g); free(ddr);
    return 0;
}
