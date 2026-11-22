// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// Licence: MIT (LICENSES/this-repo-MIT).
// The digest the clbg ports print in place of a large output (fasta,
// reverse-complement): the byte count and the 32-bit FNV-1a hash of stdin.
// Build: cc -O2 digest.c -o digest; check: ./fasta 25000000 | ./digest

#include <stdio.h>
#include <stdint.h>
int main(void){ uint32_t h=2166136261u, n=0; int c; static char buf[1<<16]; size_t k;
 while((k=fread(buf,1,sizeof buf,stdin))>0){ for(size_t i=0;i<k;i++){ h=(h^(unsigned char)buf[i])*16777619u; } n+=k; }
 printf("bytes %u\nfnv1a %u\n", n, h); return 0; }
