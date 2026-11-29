/* trace_cli.c — GPU v2 §§2,5 / VT23: optional observer executable.
 * Reuses the unchanged functional CLI and writes a separate event stream.
 * No GPU clock; timing belongs to perf2.
 */
#define main replay_main
#include "cli.c"
#undef main
#include "trace.h"

unsigned gpu2_trace_phase;
static FILE *events;
static uint64_t read_bytes, write_bytes;

void gpu2_trace_event(unsigned event, unsigned a, unsigned b, unsigned c, unsigned d)
{
    if (event == 1) read_bytes += b;
    if (event == 2) write_bytes += b;
    put(events,event); put(events,a); put(events,b); put(events,c); put(events,d);
}

int main(int argc, char **argv)
{
    if (argc != 5) {
        fprintf(stderr,"usage: %s DDR ACTIONS RESULT TRACE\n",argv[0]); return 1;
    }
    events = open_file(argv[4],"wb");
    int result = replay_main(4,argv);
    gpu2_trace_event(99,(unsigned)read_bytes,(unsigned)(read_bytes>>32),
                     (unsigned)write_bytes,(unsigned)(write_bytes>>32));
    if (fclose(events)) die("close trace");
    return result;
}
