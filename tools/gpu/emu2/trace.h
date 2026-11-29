/* trace.h — GPU v2 §§2,5 / VT23: optional read-only observation.
 * Binary little-endian records: event,a,b,c,d (five uint32 words). No clock.
 */
#ifndef GPU2_TRACE_H
#define GPU2_TRACE_H
#ifdef GPU2_TRACE
extern unsigned gpu2_trace_phase;
void gpu2_trace_event(unsigned event, unsigned a, unsigned b, unsigned c, unsigned d);
#define OBS(e,a,b,c,d) gpu2_trace_event(e,a,b,c,d)
#define PHASE(p) (gpu2_trace_phase = (p))
#define OBS_MEMORY(e,a,n,v) OBS(e,(unsigned)(a),n,v,gpu2_trace_phase)
#else
#define OBS(e,a,b,c,d) ((void)0)
#define PHASE(p) ((void)0)
#define OBS_MEMORY(e,a,n,v) ((void)0)
#endif
#endif
