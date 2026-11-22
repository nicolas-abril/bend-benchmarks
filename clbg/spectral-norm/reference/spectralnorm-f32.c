// Origin: benchmarksgame-team/benchmarksgame @ 40296663ed, public/download/benchmarksgame-sourcecode.zip, spectralnorm/spectralnorm.gcc-8.gcc, changed for this repository:
// every double is a float (eval_A divides 1.0f by the int converted to float,
// the root is sqrtf), the arithmetic of the Bend port. It prints the F32
// result that the port rounds to five decimals.
// Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause), copyright Brent Fulgham, Isaac Gouy and contributors
// Build: cc -O3 -ffp-contract=off spectralnorm-f32.c -lm; run: ./a.out 5500
// (prints 1.274222493 at 5500; the Bend port's F32 is 1.2742225).

/* The Computer Language Benchmarks Game
 * https://salsa.debian.org/benchmarksgame-team/benchmarksgame/
 *
 * Contributed by Sebastien Loisel
 */

#include <stdio.h> 
#include <stdlib.h>
#include <math.h>

float eval_A(int i, int j) { return 1.0f/(float)((i+j)*(i+j+1)/2+i+1); }

void eval_A_times_u(int N, const float u[], float Au[])
{
  int i,j;
  for(i=0;i<N;i++)
    {
      Au[i]=0;
      for(j=0;j<N;j++) Au[i]+=eval_A(i,j)*u[j];
    }
}

void eval_At_times_u(int N, const float u[], float Au[])
{
  int i,j;
  for(i=0;i<N;i++)
    {
      Au[i]=0;
      for(j=0;j<N;j++) Au[i]+=eval_A(j,i)*u[j];
    }
}

void eval_AtA_times_u(int N, const float u[], float AtAu[])
{ float v[N]; eval_A_times_u(N,u,v); eval_At_times_u(N,v,AtAu); }

int main(int argc, char *argv[])
{
  int i;
  const int N = ((argc == 2) ? atoi(argv[1]) : 100);
  float u[N],v[N],vBv,vv;
  for(i=0;i<N;i++) u[i]=1;
  for(i=0;i<10;i++)
    {
      eval_AtA_times_u(N,u,v);
      eval_AtA_times_u(N,v,u);
    }
  vBv=vv=0;
  for(i=0;i<N;i++) { vBv+=u[i]*v[i]; vv+=v[i]*v[i]; }
  printf("%0.9f\n",sqrtf(vBv/vv));
  return 0;
}

