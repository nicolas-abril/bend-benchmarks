// Origin: NIST SciMark 2.0, ANSI C version, scimark2_1c.zip from https://math.nist.gov/scimark2/
// (sha256 223464cd7e90b4c22e2af08dbae6f6faa33e65b01e1c58e5a176837bc67958be), Stopwatch.h
// Licence: public domain (US Government work, NIST; LICENSES/scimark-public-domain)
// Copied unchanged apart from this header. Build: cc -O3 *.c -lm -o scimark2


#include <time.h>

typedef struct{
    int running;        /* boolean */
    double last_time;
    double total;

} *Stopwatch, Stopwatch_struct;



double seconds();

void Stopwtach_reset(Stopwatch Q);

Stopwatch new_Stopwatch(void);
void Stopwatch_delete(Stopwatch S);
void Stopwatch_start(Stopwatch Q);
void Stopwatch_resume(Stopwatch Q);
void Stopwatch_stop(Stopwatch Q);
double Stopwatch_read(Stopwatch Q);
        
