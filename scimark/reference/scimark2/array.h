// Origin: NIST SciMark 2.0, ANSI C version, scimark2_1c.zip from https://math.nist.gov/scimark2/
// (sha256 223464cd7e90b4c22e2af08dbae6f6faa33e65b01e1c58e5a176837bc67958be), array.h
// Licence: public domain (US Government work, NIST; LICENSES/scimark-public-domain)
// Copied unchanged apart from this header. Build: cc -O3 *.c -lm -o scimark2


#ifndef ARRAY_H
#define ARRAY_H

double **new_Array2D_double(int M, int N);
void Array2D_double_delete(int M, int N, double **A);
void Array2D_double_copy(int M, int N, double **B, double **A);

#endif
