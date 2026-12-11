// Origin: NIST SciMark 2.0, ANSI C version, scimark2_1c.zip from https://math.nist.gov/scimark2/
// (sha256 223464cd7e90b4c22e2af08dbae6f6faa33e65b01e1c58e5a176837bc67958be), Random.h,
// changed for this repository: every double is a float, with float literals (1.0f)
// and float math (fabsf; sin through SIN, (float) sin(x), as Bend's F32.sin), so
// that it computes what the Bend ports compute in F32 (Random_nextDouble keeps
// its name; in array.c the double in the names became float). Built by driver.c.
// Licence: public domain (US Government work, NIST; LICENSES/scimark-public-domain)

typedef struct
{
  int m[17];                        
  int seed;                             
  int i;                                /* originally = 4 */
  int j;                                /* originally =  16 */
  int /*boolean*/ haveRange;            /* = false; */
  float left;                          /*= 0.0; */
  float right;                         /* = 1.0; */
  float width;                         /* = 1.0; */
}
Random_struct, *Random;

Random new_Random_seed(int seed);
float Random_nextDouble(Random R);
void Random_delete(Random R);
float *RandomVector(int N, Random R);
float **RandomMatrix(int M, int N, Random R);
