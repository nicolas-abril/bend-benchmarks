// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// Licence: MIT (LICENSES/this-repo-MIT).
// The input files of calx's benchmarks, as ellipog/calx @ 662de4a008
// bench/inputs.calx makes them (its xorshift64* generator, seeds and
// formats), at any size: the files the C references in calx/*/reference/
// and the Bend ports read (calx/inputs.sh writes them at calx's sizes).
//
//   inputs csv N            > sales.csv    N rows of sales after a header
//   inputs log N            > access.log   N access-log lines
//   inputs words N          > words.txt    N words of Zipf text (f64, as calx)
//   inputs words-fixed N    > words.txt    the same with the Bend port's draw
//   inputs numbers N S DIR                 DIR/ints.bin, floats.bin (N each)
//                                          and strings.txt (S lines)
//
// calx's sizes: csv 1,000,000, log 1,000,000, words 5,000,000, numbers
// 5,000,000 and 1,000,000. `words` is calx's draw; `words-fixed` draws each
// word the way the earlier wordcount port did in the program, with the
// harmonic sums in 43-bit fixed point instead of f64 (the same bytes at
// 5,000,000 words).
// Build: cc -O2 inputs.c -o inputs
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint64_t s;

static uint64_t next(void) {
    s ^= s >> 12;
    s ^= s << 25;
    s ^= s >> 27;
    return s * 0x2545F4914F6CDD1Dull;
}

static uint64_t below(uint64_t n) { return (next() >> 11) % n; }

static void sales(uint64_t n) {
    static const char *regions[] = {"north", "south", "east", "west", "central"};
    static const char *products[] = {"widget", "gadget", "\"bolt, large\"", "\"nut, small\"",
                                     "\"gizmo \"\"pro\"\"\"", "sprocket", "flange", "\"pipe, 2 m\""};
    s = 20261112;
    fputs("date,region,product,quantity,price\n", stdout);
    for (uint64_t i = 0; i < n; i++) {
        uint64_t month = 1 + below(12);
        uint64_t day = 1 + below(28);
        const char *region = regions[below(5)];
        const char *product = products[below(8)];
        uint64_t quantity = 1 + below(50);
        uint64_t cents = 99 + below(99900);
        printf("2026-%02llu-%02llu,%s,%s,%llu,%llu.%02llu\n", (unsigned long long)month, (unsigned long long)day,
               region, product, (unsigned long long)quantity, (unsigned long long)(cents / 100),
               (unsigned long long)(cents % 100));
    }
}

static int ends_with(const char *s, char c) { size_t n = strlen(s); return n > 0 && s[n - 1] == c; }

static void access_log(uint64_t n) {
    static const char *methods[] = {"GET", "GET", "GET", "GET", "POST", "PUT", "DELETE"};
    static const char *paths[] = {"/", "/index.html", "/api/items", "/api/items/", "/api/users/",
                                  "/static/app.js", "/static/style.css", "/login", "/search?q=", "/api/orders/"};
    static const int statuses[] = {200, 200, 200, 200, 200, 200, 304, 301, 404, 500, 201, 204};
    static const char *agents[] = {"Mozilla/5.0 (Windows NT 10.0; Win64; x64)", "Mozilla/5.0 (X11; Linux x86_64)",
                                   "curl/8.4.0", "Go-http-client/1.1", "python-requests/2.32"};
    s = 1112;
    uint64_t seconds = 0;
    for (uint64_t i = 0; i < n; i++) {
        seconds += below(3);
        uint64_t hour = (seconds / 3600) % 24, minute = (seconds / 60) % 60, second = seconds % 60;
        uint64_t a = below(4), b = below(256), c = below(256);
        char path[64];
        const char *p = paths[below(10)];
        strcpy(path, p);
        if ((ends_with(p, '/') && strlen(p) > 1) || ends_with(p, '='))
            sprintf(path + strlen(path), "%llu", (unsigned long long)below(5000));
        int status = statuses[below(12)];
        uint64_t size = status == 304 || status == 204 ? 0 : 200 + below(50000);
        const char *agent = agents[below(5)];
        const char *method = methods[below(7)];
        printf("10.%llu.%llu.%llu - - [12/Nov/2026:%02llu:%02llu:%02llu +0000] \"%s %s HTTP/1.1\" %d %llu \"-\" \"%s\"\n",
               (unsigned long long)a, (unsigned long long)b, (unsigned long long)c, (unsigned long long)hour,
               (unsigned long long)minute, (unsigned long long)second, method, path, status,
               (unsigned long long)size, agent);
    }
}

// The 43-bit fixed-point draw of calx/wordcount/main.bend: term r of the
// harmonic sum is 2^43 / (r + 1) rounded to nearest, cum[r] the sum of
// terms 0..r, and a draw u (53 bits) maps to x = floor(u * cum[49999] / 2^53).
static void words(uint64_t n, int fixed) {
    s = 777;
    const char *letters = "etaoinshrdlucmfwypvbgkqjxz";
    static char vocab[50000][16];
    for (int v = 0; v < 50000; v++) {
        uint64_t len = 2 + below(9) + below(4);
        for (uint64_t k = 0; k < len; k++) {
            uint64_t a = below(26), b = below(26);
            vocab[v][k] = letters[a < b ? a : b];
        }
        vocab[v][len] = 0;
    }
    static double cumulative[50000];
    static uint64_t cum[50000];
    double sum = 0.0;
    uint64_t total = 0;
    for (int r = 0; r < 50000; r++) {
        sum += 1.0 / (double)(r + 1);
        cumulative[r] = sum;
        total += ((1ull << 44) / (uint64_t)(r + 1) + 1) / 2;
        cum[r] = total;
    }
    for (uint64_t i = 0; i < n; i++) {
        uint64_t u = next() >> 11;
        size_t lo = 0, hi = 49999;
        if (fixed) {
            uint64_t x = (uint64_t)(((unsigned __int128)u * total) >> 53);
            while (lo < hi) {
                size_t mid = (lo + hi) / 2;
                if (cum[mid] < x) lo = mid + 1;
                else hi = mid;
            }
        } else {
            double x = (double)u / 9007199254740992.0 * sum;
            while (lo < hi) {
                size_t mid = (lo + hi) / 2;
                if (cumulative[mid] < x) lo = mid + 1;
                else hi = mid;
            }
        }
        const char *w = vocab[lo];
        if (below(10) == 0) {
            putchar(w[0] - 32);
            fputs(w + 1, stdout);
        } else {
            fputs(w, stdout);
        }
        uint64_t p = below(20);
        if (p == 0) putchar('.');
        else if (p == 1) putchar(',');
        else if (p == 2) fputs("'s", stdout);
        putchar(i % 12 == 11 ? '\n' : ' ');
    }
}

static void write_file(const char *dir, const char *name, const void *data, size_t size) {
    char path[4096];
    snprintf(path, sizeof path, "%s/%s", dir, name);
    FILE *f = fopen(path, "wb");
    if (!f || fwrite(data, 1, size, f) != size) {
        perror(path);
        exit(1);
    }
    fclose(f);
}

// ints.bin and floats.bin: n little-endian 8-byte numbers each (the machines
// this runs on are little-endian), drawn in turn; then the strings.
static void numbers(uint64_t n, uint64_t strings, const char *dir) {
    s = 5150;
    uint64_t *ints = malloc(n * 8);
    double *floats = malloc(n * 8);
    for (uint64_t i = 0; i < n; i++) {
        ints[i] = next() >> 1;
        floats[i] = (double)(next() >> 11) / 9007199254740992.0 * 1000000.0;
    }
    write_file(dir, "ints.bin", ints, n * 8);
    write_file(dir, "floats.bin", floats, n * 8);
    char *text = malloc(strings * 17 + 1);
    size_t at = 0;
    for (uint64_t i = 0; i < strings; i++) {
        uint64_t len = 8 + below(9);
        for (uint64_t k = 0; k < len; k++) text[at++] = (char)(97 + below(26));
        text[at++] = '\n';
    }
    write_file(dir, "strings.txt", text, at);
    free(ints);
    free(floats);
    free(text);
}

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: inputs csv|log|words|words-fixed N | inputs numbers N S DIR\n");
        return 2;
    }
    uint64_t n = strtoull(argv[2], NULL, 10);
    if (!strcmp(argv[1], "csv")) sales(n);
    else if (!strcmp(argv[1], "log")) access_log(n);
    else if (!strcmp(argv[1], "words")) words(n, 0);
    else if (!strcmp(argv[1], "words-fixed")) words(n, 1);
    else if (!strcmp(argv[1], "numbers") && argc == 5) numbers(n, strtoull(argv[3], NULL, 10), argv[4]);
    else {
        fprintf(stderr, "inputs: unknown kind %s\n", argv[1]);
        return 2;
    }
    return 0;
}
