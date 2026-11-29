/* test_bridge.c — gpu-v2 §§2–6 differential-test access to private arithmetic.
 * Included only in the test shared object, never the public library or CLI.
 * Host only; no clock domain.
 */
#include "gpu2_emu.c"

uint32_t gpu2_test_fma(uint32_t a, uint32_t b, uint32_t c) { return fma32(a,b,c); }
uint32_t gpu2_test_sfu(int op, uint32_t a) { return sfu(op,a); }
void gpu2_test_done(struct gpu2_emu *g, uint32_t n) { g->done_count = n; }
void gpu2_test_render(struct gpu2_emu *g, uint32_t a, uint32_t range) { render(g,a,range); }
void gpu2_test_source(const int64_t *xy, const int64_t *values, int64_t *out, int n)
{
    XY v[3] = {{0}}; BF b[3] = {{0}};
    for (int i = 0; i < n; ++i) {
        v[i] = (XY){xy[2*i],xy[2*i+1]};
        b[i] = (BF){(I)(uint64_t)values[3*i] | (I)values[3*i+1]*((I)1<<64),
                    (int)values[3*i+2]};
    }
    XY anchor = v[0];
    for (int i = 1; i < n; ++i) {
        if (v[i].x < anchor.x) anchor.x = v[i].x;
        if (v[i].y < anchor.y) anchor.y = v[i].y;
    }
    anchor.x = floor_div(anchor.x,1024)*64; anchor.y = floor_div(anchor.y,1024)*64;
    Plane p = source_primitive(v,b,anchor,n);
    I fields[3] = {p.s,p.gx,p.gy};
    for (int i = 0; i < 3; ++i) {
        out[2*i] = (int64_t)fields[i]; out[2*i+1] = (int64_t)(fields[i]>>64);
    }
    out[6] = p.e;
}
void gpu2_test_env(int *color, int *tex, int *primary, uint32_t *state)
{ environment(color,tex,primary,state); }
static BF gpu2_test_bf(const int64_t *a)
{ return (BF){(I)(uint64_t)a[0] + (I)a[1]*((I)1<<64),(int)a[2]}; }
static void gpu2_test_bf_out(int64_t *a, BF b)
{ a[0] = (int64_t)b.m; a[1] = (int64_t)(b.m>>64); a[2] = b.e; }
void gpu2_test_uv(const int64_t *inputs, int64_t *out)
{
    BF inv = pinverse(pnormal(gpu2_test_bf(inputs+6)));
    for (int c = 0; c < 2; ++c)
        gpu2_test_bf_out(out+3*c,pmul(pnormal(gpu2_test_bf(inputs+3*c)),inv));
}
int gpu2_test_lod(const int64_t *inputs, int width, int height)
{
    BF quad[4][2];
    for (int i = 0; i < 4; ++i) for (int c = 0; c < 2; ++c)
        quad[i][c] = gpu2_test_bf(inputs+3*(i*2+c));
    return lod(quad,width,height);
}
void gpu2_test_geometry(struct gpu2_emu *g, uint32_t *info, uint32_t *state,
                        uint64_t *code, uint32_t *constants, uint32_t *tails,
                        int primitive, int count, uint16_t *indices)
{
    Frame f = {0};
    words(g,info[0],f.target,8);
    f.width = f.target[5] & 4095; f.height = f.target[5] >> 12 & 4095;
    f.columns = (f.width+63)/64; f.count = f.columns*((f.height+63)/64);
    f.va = info[1]; f.ca = info[2]; f.next = info[3];
    f.tails = calloc((size_t)f.count,sizeof *f.tails);
    if (!f.tails) { perror("test tails"); abort(); }
    for (int i = 0; i < f.count; ++i) {
        Tail *t = &f.tails[i]; uint32_t *a = tails+19*i;
        t->address = a[0]; t->state = a[1]; t->has_state = (int)a[2]; t->count = (int)a[3];
        memcpy(t->items,a+4,60);
    }
    memcpy(g->state,state,128); g->pixel_address = state[32];
    memcpy(g->program,code,sizeof g->program); memcpy(g->constants,constants,sizeof g->constants);
    for (int i = 0; i < count; ++i) writen(g,0x700000+2*i,indices[i],2);
    uint32_t w[8] = {0x21,0,0x700000,(uint32_t)primitive,0,(uint32_t)count,0,0};
    draw(g,&f,w);
    info[1] = f.va; info[2] = f.ca; info[3] = f.next;
    for (int i = 0; i < f.count; ++i) {
        Tail *t = &f.tails[i]; uint32_t *a = tails+19*i;
        a[0] = t->address; a[1] = t->state; a[2] = (uint32_t)t->has_state;
        a[3] = (uint32_t)t->count; memcpy(a+4,t->items,60);
    }
    free(f.tails);
}
