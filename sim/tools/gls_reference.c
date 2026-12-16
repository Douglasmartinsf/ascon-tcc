/* Gera a carga da simulação com netlist do ascon_aead128 a partir dos 800
 * vetores v1.2 sem padding (sim/tools/gls_vectors.py), cifrando cada um com o
 * aead.c pinado e não modificado. O formato segue o corpus público de
 * pt_reference.c (barramento little-endian de 128 bits), com bytes não usados
 * do barramento em zero e tag completa de 16 bytes:
 *
 *   800
 *   <amostra> <count> <alen> <plen> <transf. AD> <transf. PT>
 *   <chave> <nonce>
 *   <bytes> <last> <AD>                      (uma linha por transferência AD)
 *   <bytes> <last> <PT> <ciphertext>         (uma linha por transferência PT)
 *   <tag>
 */
#include <inttypes.h>
#include <stdio.h>
#include <string.h>
#include "crypto_aead.h"
#include "word.h"

#ifndef VECTOR_COUNT
#define VECTOR_COUNT 800
#endif
#define MAX_BYTES 1024

static int parse_hex(const char *text, uint8_t *bytes, int expected) {
  if (!strcmp(text, "-")) return expected == 0 ? 0 : -1;
  if ((int)strlen(text) != 2 * expected) return -1;
  for (int b = 0; b < expected; ++b) {
    unsigned value;
    if (sscanf(text + 2 * b, "%2x", &value) != 1) return -1;
    bytes[b] = (uint8_t)value;
  }
  return 0;
}

static void emit_bus(FILE *f, const uint8_t *bytes, int count) {
  uint8_t bus[16] = {0};
  if (count) memcpy(bus, bytes, (size_t)count);
  fprintf(f, "%016" PRIx64 "%016" PRIx64, LOADBYTES(bus + 8, 8), LOADBYTES(bus, 8));
}

int main(int argc, char **argv) {
  if (argc != 3) return 2;
  FILE *in = fopen(argv[1], "r"), *out = fopen(argv[2], "w");
  if (!in || !out) return 2;
  int total;
  if (fscanf(in, "%d", &total) != 1 || total != VECTOR_COUNT) return 3;
  fprintf(out, "%d\n", total);
  int ad_total = 0, pt_total = 0, cipher_blocks = 0;
  long ad_bytes_total = 0, pt_bytes_total = 0;
  static char key_hex[64], nonce_hex[64], ad_hex[2 * MAX_BYTES + 2], pt_hex[2 * MAX_BYTES + 2];
  for (int sample = 0; sample < total; ++sample) {
    int count, alen, plen;
    uint8_t key[16], nonce[16], ad[MAX_BYTES], pt[MAX_BYTES], output[MAX_BYTES + 16];
    if (fscanf(in, "%d %d %d %63s %63s %2049s %2049s", &count, &alen, &plen, key_hex,
               nonce_hex, ad_hex, pt_hex) != 7 ||
        alen < 0 || alen > MAX_BYTES || plen < 0 || plen > MAX_BYTES ||
        parse_hex(key_hex, key, 16) || parse_hex(nonce_hex, nonce, 16) ||
        parse_hex(ad_hex, ad, alen) || parse_hex(pt_hex, pt, plen))
      return 3;
    unsigned long long length = 0;
    if (crypto_aead_encrypt(output, &length, pt, (unsigned long long)plen, ad,
                            (unsigned long long)alen, NULL, nonce, key) != 0 ||
        length != (unsigned long long)plen + 16)
      return 4;
    int ad_transfers = alen ? (alen + 15) / 16 : 1;
    int pt_transfers = plen ? (plen + 15) / 16 : 1;
    fprintf(out, "%d %d %d %d %d %d\n", sample, count, alen, plen, ad_transfers, pt_transfers);
    emit_bus(out, key, 16);
    fputc(' ', out);
    emit_bus(out, nonce, 16);
    fputc('\n', out);
    for (int transfer = 0; transfer < ad_transfers; ++transfer) {
      int bytes = alen - 16 * transfer;
      if (bytes > 16) bytes = 16;
      fprintf(out, "%d %d ", bytes, transfer == ad_transfers - 1);
      emit_bus(out, ad + 16 * transfer, bytes);
      fputc('\n', out);
    }
    for (int transfer = 0; transfer < pt_transfers; ++transfer) {
      int bytes = plen - 16 * transfer;
      if (bytes > 16) bytes = 16;
      fprintf(out, "%d %d ", bytes, transfer == pt_transfers - 1);
      emit_bus(out, pt + 16 * transfer, bytes);
      fputc(' ', out);
      emit_bus(out, output + 16 * transfer, bytes);
      fputc('\n', out);
      if (bytes) ++cipher_blocks;
    }
    emit_bus(out, output + plen, 16);
    fputc('\n', out);
    ad_total += ad_transfers;
    pt_total += pt_transfers;
    ad_bytes_total += alen;
    pt_bytes_total += plen;
  }
  char trailing[2];
  if (fscanf(in, "%1s", trailing) != EOF) return 3;
  int io_failed = ferror(in) || ferror(out);
  if (fclose(in) != 0 || fclose(out) != 0 || io_failed) return 5;
  printf("[GLS_REFERENCE] CASES: %d\n[GLS_REFERENCE] AD_TRANSFERS: %d\n"
         "[GLS_REFERENCE] PT_TRANSFERS: %d\n[GLS_REFERENCE] CIPHER_BLOCKS: %d\n"
         "[GLS_REFERENCE] AD_BYTES: %ld\n[GLS_REFERENCE] PT_BYTES: %ld\n"
         "[GLS_REFERENCE] PASS\n",
         total, ad_total, pt_total, cipher_blocks, ad_bytes_total, pt_bytes_total);
  return 0;
}
