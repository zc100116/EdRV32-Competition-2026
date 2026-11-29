/* gpu2_emu.h — gpu-v2-spec v0.25 §§2–6: serial functional model.
 * Caller owns DDR starting at physical address zero. No clock domain.
 */
#ifndef GPU2_EMU_H
#define GPU2_EMU_H
#include <stddef.h>
#include <stdint.h>
struct gpu2_emu;
struct gpu2_emu *gpu2_emu_create(uint8_t *ddr, size_t bytes);
void gpu2_emu_destroy(struct gpu2_emu *gpu);
uint32_t gpu2_emu_read(const struct gpu2_emu *gpu, uint32_t offset);
void gpu2_emu_write(struct gpu2_emu *gpu, uint32_t offset, uint32_t value);
int gpu2_emu_irq(const struct gpu2_emu *gpu);
void gpu2_emu_run(struct gpu2_emu *gpu);
#endif
