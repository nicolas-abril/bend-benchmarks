// Origin: NIST SciMark 2.0, ANSI C version, scimark2_1c.zip from https://math.nist.gov/scimark2/
// (sha256 223464cd7e90b4c22e2af08dbae6f6faa33e65b01e1c58e5a176837bc67958be), FFT.c,
// changed for this repository: every double is a float, with float literals (1.0f)
// and float math (fabsf; sin through SIN, (float) sin(x), as Bend's F32.sin), so
// that it computes what the Bend ports compute in F32 (Random_nextDouble keeps
// its name; in array.c the double in the names became float). Built by driver.c.
// Licence: public domain (US Government work, NIST; LICENSES/scimark-public-domain)

#include <stdio.h>
#include <stdlib.h>
#include <math.h>

#include "FFT.h"

#define PI  3.1415926535897932f

/* sin of a float, as Bend's F32.sin computes it: sin in double, rounded to float */
#define SIN(x) ((float) sin(x))

/*-----------------------------------------------------------------------*/

static int int_log2(int n);

float FFT_num_flops(int N)
{

     float Nd = (float) N;
     float logN = (float) int_log2(N);

     return (5.0f*Nd-2)*logN + 2*(Nd+1);
}

static int int_log2 (int n)
{
    int k = 1;
    int log = 0;
    for(/*k=1*/; k < n; k *= 2, log++);
    if (n != (1 << log))
    {
      printf("FFT: Data length is not a power of 2!: %d ",n);
      exit(1);
    }
    return log; 
}

static void FFT_transform_internal (int N, float *data, int direction) {
    int n = N/2;
    int bit = 0;
    int logn;
    int dual = 1;

    if (n == 1) return;         /* Identity operation! */
    logn = int_log2(n);


    if (N == 0) return;    

    /* bit reverse the input data for decimation in time algorithm */
    FFT_bitreverse(N, data) ;

    /* apply fft recursion */
    /* this loop executed int_log2(N) times */
    for (bit = 0; bit < logn; bit++, dual *= 2) {
      float w_real = 1.0f;
      float w_imag = 0.0f;
      int a;
      int b;

      float theta = 2.0f * direction * PI / (2.0f * (float) dual);
      float s = SIN(theta);
      float t = SIN(theta / 2.0f);
      float s2 = 2.0f * t * t;

      for (a=0, b = 0; b < n; b += 2 * dual) {
        int i = 2*b ;
        int j = 2*(b + dual);

        float wd_real = data[j] ;
        float wd_imag = data[j+1] ;
          
        data[j]   = data[i]   - wd_real;
        data[j+1] = data[i+1] - wd_imag;
        data[i]  += wd_real;
        data[i+1]+= wd_imag;
      }
      
      /* a = 1 .. (dual-1) */
      for (a = 1; a < dual; a++) {
        /* trignometric recurrence for w-> exp(i theta) w */
        {
          float tmp_real = w_real - s * w_imag - s2 * w_real;
          float tmp_imag = w_imag + s * w_real - s2 * w_imag;
          w_real = tmp_real;
          w_imag = tmp_imag;
        }
        for (b = 0; b < n; b += 2 * dual) {
          int i = 2*(b + a);
          int j = 2*(b + a + dual);

          float z1_real = data[j];
          float z1_imag = data[j+1];
              
          float wd_real = w_real * z1_real - w_imag * z1_imag;
          float wd_imag = w_real * z1_imag + w_imag * z1_real;

          data[j]   = data[i]   - wd_real;
          data[j+1] = data[i+1] - wd_imag;
          data[i]  += wd_real;
          data[i+1]+= wd_imag;
        }
      }
    }
  }


void FFT_bitreverse(int N, float *data) {
    /* This is the Goldrader bit-reversal algorithm */
    int n=N/2;
    int nm1 = n-1;
    int i=0; 
    int j=0;
    for (; i < nm1; i++) {

      /*int ii = 2*i; */
      int ii = i << 1;

      /*int jj = 2*j; */
      int jj = j << 1;

      /* int k = n / 2 ; */
      int k = n >> 1;

      if (i < j) {
        float tmp_real    = data[ii];
        float tmp_imag    = data[ii+1];
        data[ii]   = data[jj];
        data[ii+1] = data[jj+1];
        data[jj]   = tmp_real;
        data[jj+1] = tmp_imag; }

      while (k <= j) 
      {
        /*j = j - k ; */
        j -= k;

        /*k = k / 2 ;  */
        k >>= 1 ; 
      }
      j += k ;
    }
  }


void FFT_transform(int N, float *data)
{
    FFT_transform_internal(N, data, -1);
}


void FFT_inverse(int N, float *data)
{
    int n = N/2;
    float norm = 0.0f;
    int i=0;
    FFT_transform_internal(N, data, +1);

    /* Normalize */


    norm=1/((float) n);
    for(i=0; i<N; i++)
      data[i] *= norm;
  
}


