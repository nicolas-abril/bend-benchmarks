// Origin: NIST SciMark 2.0, ANSI C version, scimark2_1c.zip from https://math.nist.gov/scimark2/
// (sha256 223464cd7e90b4c22e2af08dbae6f6faa33e65b01e1c58e5a176837bc67958be), kernel.h
// Licence: public domain (US Government work, NIST; LICENSES/scimark-public-domain)
// Copied unchanged apart from this header. Build: cc -O3 *.c -lm -o scimark2

#ifndef KERNEL_H
#define KERNEL_H

double kernel_measureFFT( int FFT_size, double min_time, Random R);
double kernel_measureSOR( int SOR_size, double min_time, Random R);
double kernel_measureMonteCarlo( double min_time, Random R);
double kernel_measureSparseMatMult(int Sparse_size_N,
    int Sparse_size_nz, double min_time, Random R);
double kernel_measureLU( int LU_size, double min_time, Random R);

#endif
