// Origin: NIST SciMark 2.0, ANSI C version, scimark2_1c.zip from https://math.nist.gov/scimark2/
// (sha256 223464cd7e90b4c22e2af08dbae6f6faa33e65b01e1c58e5a176837bc67958be), SOR.c,
// changed for this repository: every double is a float, with float literals (1.0f)
// and float math (fabsf; sin through SIN, (float) sin(x), as Bend's F32.sin), so
// that it computes what the Bend ports compute in F32 (Random_nextDouble keeps
// its name; in array.c the double in the names became float). Built by driver.c.
// Licence: public domain (US Government work, NIST; LICENSES/scimark-public-domain)

#include "SOR.h"

    float SOR_num_flops(int M, int N, int num_iterations)
    {
        float Md = (float) M;
        float Nd = (float) N;
        float num_iterD = (float) num_iterations;

        return (Md-1)*(Nd-1)*num_iterD*6.0f;
    }

    void SOR_execute(int M, int N, float omega, float **G, int 
            num_iterations)
    {

        float omega_over_four = omega * 0.25f;
        float one_minus_omega = 1.0f - omega;

        /* update interior points */

        int Mm1 = M-1;
        int Nm1 = N-1; 
        int p;
        int i;
        int j;
        float *Gi;
        float *Gim1;
        float *Gip1;

        for (p=0; p<num_iterations; p++)
        {
            for (i=1; i<Mm1; i++)
            {
                Gi = G[i];
                Gim1 = G[i-1];
                Gip1 = G[i+1];
                for (j=1; j<Nm1; j++)
                    Gi[j] = omega_over_four * (Gim1[j] + Gip1[j] + Gi[j-1] 
                                + Gi[j+1]) + one_minus_omega * Gi[j];
            }
        }
    }
            
