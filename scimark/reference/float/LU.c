// Origin: NIST SciMark 2.0, ANSI C version, scimark2_1c.zip from https://math.nist.gov/scimark2/
// (sha256 223464cd7e90b4c22e2af08dbae6f6faa33e65b01e1c58e5a176837bc67958be), LU.c,
// changed for this repository: every double is a float, with float literals (1.0f)
// and float math (fabsf; sin through SIN, (float) sin(x), as Bend's F32.sin), so
// that it computes what the Bend ports compute in F32 (Random_nextDouble keeps
// its name; in array.c the double in the names became float). Built by driver.c.
// Licence: public domain (US Government work, NIST; LICENSES/scimark-public-domain)

#include <math.h>
#include "LU.h"

float LU_num_flops(int N)
{
        /* rougly 2/3*N^3 */

    float Nd = (float) N;

    return (2.0f * Nd *Nd *Nd/ 3.0f);
}


void LU_copy_matrix(int M, int N, float **lu, float **A)
{
    int i;
    int j;

    for (i=0; i<M; i++)
        for (j=0; j<N; j++)
            lu[i][j] = A[i][j];
}


int LU_factor(int M, int N, float **A,  int *pivot)
{
 

    int minMN =  M < N ? M : N;
    int j=0;

    for (j=0; j<minMN; j++)
    {
        /* find pivot in column j and  test for singularity. */

        int jp=j;
        int i;
        
        float t = fabsf(A[j][j]);
        for (i=j+1; i<M; i++)
        {
            float ab = fabsf(A[i][j]);
            if ( ab > t)
            {
                jp = i;
                t = ab;
            }
        }
        
        pivot[j] = jp;

        /* jp now has the index of maximum element  */
        /* of column j, below the diagonal          */

        if ( A[jp][j] == 0 )                 
            return 1;       /* factorization failed because of zero pivot */


        if (jp != j)
        {
            /* swap rows j and jp */
            float *tA = A[j];
            A[j] = A[jp];
            A[jp] = tA;
        }

        if (j<M-1)                /* compute elements j+1:M of jth column  */
        {
            /* note A(j,j), was A(jp,p) previously which was */
            /* guarranteed not to be zero (Label #1)         */

            float recp =  1.0f / A[j][j];
            int k;
            for (k=j+1; k<M; k++)
                A[k][j] *= recp;
        }


        if (j < minMN-1)
        {
            /* rank-1 update to trailing submatrix:   E = E - x*y; */
            /* E is the region A(j+1:M, j+1:N) */
            /* x is the column vector A(j+1:M,j) */
            /* y is row vector A(j,j+1:N)        */

            int ii;
            for (ii=j+1; ii<M; ii++)
            {
                float *Aii = A[ii];
                float *Aj = A[j];
                float AiiJ = Aii[j];
                int jj;
                for (jj=j+1; jj<N; jj++)
                  Aii[jj] -= AiiJ * Aj[jj];

            }
        }
    }

    return 0;
}

