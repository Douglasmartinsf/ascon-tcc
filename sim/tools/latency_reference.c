/* Gera estímulos públicos de latência para ascon_aead128 com o aead.c fixado.
 *
 * Uso: latency_reference <pares.txt> <estimulos.txt> <esperado.txt>
 *
 * pares.txt: primeira linha N; depois N linhas "id alen plen" (bytes não
 * preenchidos). Os dados repetem o conteúdo dos 800 vetores legados: chave
 * 00..0f, nonce 10..1f, AD 0x30+i e PT 0x20+i. O arquivo de estímulos segue o
 * formato do corpus público (top.txt) e o esperado traz "id len ct||tag".
 * Os ganchos de trace (-DASCON_PRINT_STATE) contam as permutações executadas
 * pela referência para conferir o número de transferências e de p[8]. */
#include <inttypes.h>
#include <stdio.h>
#include <string.h>
#include "crypto_aead.h"
#include "permutations.h"
#include "word.h"

#define MAX_BYTES 256

static int init_count, ad_ops, pt_ops, domain_count, tail_count;
static int final_first_count, final_last_count, round_count;

void print(const char *text) { (void)text; }
void printbytes(const char *text, const uint8_t *b, uint64_t len) {
  (void)text; (void)b; (void)len;
}
void printword(const char *text, uint64_t word) { (void)text; (void)word; }
void printstate(const char *text, const ascon_state_t *s) {
  (void)s;
  if (!strcmp(text, "init 2nd key xor")) ++init_count;
  else if (!strcmp(text, "absorb adata") || !strcmp(text, "pad adata")) ++ad_ops;
  else if (!strcmp(text, "absorb plaintext")) ++pt_ops;
  else if (!strcmp(text, "domain separation")) ++domain_count;
  else if (!strcmp(text, "pad plaintext")) ++tail_count;
  else if (!strcmp(text, "final 1st key xor")) ++final_first_count;
  else if (!strcmp(text, "final 2nd key xor")) ++final_last_count;
  else if (!strcmp(text, " round output")) ++round_count;
}

/* Barramento LE de 128 bits: byte j em [8*j +: 8]; bytes altos não usados
 * recebem lixo não nulo, como no corpus público, para exercitar a máscara. */
static void emit_bus(FILE *f, const uint8_t *bytes, int offset, int count) {
  uint8_t bus[16];
  for (int b = 0; b < 16; ++b)
    bus[b] = b < count ? bytes[offset + b] : (uint8_t)(0xa5 ^ b);
  fprintf(f, "%016" PRIx64 "%016" PRIx64 "\n", LOADBYTES(bus + 8, 8), LOADBYTES(bus, 8));
}

static void emit_padded(FILE *f, const uint8_t *bytes, int offset, int count) {
  uint8_t bus[16] = {0};
  if (count) memcpy(bus, bytes + offset, (size_t)count);
  fprintf(f, "%016" PRIx64 "%016" PRIx64 "\n", LOADBYTES(bus + 8, 8), LOADBYTES(bus, 8));
}

int main(int argc, char **argv) {
  if (argc != 4) return 2;
  FILE *pairs = fopen(argv[1], "r"), *stim = fopen(argv[2], "w"), *expected = fopen(argv[3], "w");
  if (!pairs || !stim || !expected) return 2;
  int total = 0;
  if (fscanf(pairs, "%d", &total) != 1 || total <= 0) return 3;
  fprintf(stim, "%d\n", total);
  long total_ad = 0, total_pt = 0, total_perms = 0;
  for (int sample = 0; sample < total; ++sample) {
    int id, alen, plen;
    if (fscanf(pairs, "%d %d %d", &id, &alen, &plen) != 3 || id != sample ||
        alen < 0 || alen > MAX_BYTES || plen < 0 || plen > MAX_BYTES) return 3;
    uint8_t key_nonce[32], ad[MAX_BYTES], pt[MAX_BYTES], output[MAX_BYTES + 16];
    for (int b = 0; b < 32; ++b) key_nonce[b] = (uint8_t)b;
    for (int b = 0; b < alen; ++b) ad[b] = (uint8_t)(0x30 + b);
    for (int b = 0; b < plen; ++b) pt[b] = (uint8_t)(0x20 + b);
    init_count = ad_ops = pt_ops = domain_count = tail_count = 0;
    final_first_count = final_last_count = round_count = 0;
    unsigned long long length = 0;
    if (crypto_aead_encrypt(output, &length, pt, (unsigned long long)plen, ad,
                            (unsigned long long)alen, NULL, key_nonce + 16, key_nonce) != 0 ||
        length != (unsigned long long)(plen + 16)) return 4;
    /* Permutações esperadas: p[12] na inicialização e na finalização; p[8]
     * por bloco de AD (incluindo o padding extra) e por bloco PT completo. */
    int expected_ad_ops = alen ? alen / 16 + 1 : 0;
    if (init_count != 1 || domain_count != 1 || tail_count != 1 || final_first_count != 1 ||
        final_last_count != 1 || ad_ops != expected_ad_ops || pt_ops != plen / 16 ||
        round_count != 24 + 8 * (ad_ops + pt_ops)) return 4;
    int ad_transfers = alen ? (alen + 15) / 16 : 1;
    int pt_transfers = plen ? (plen + 15) / 16 : 1;
    fprintf(stim, "%d %d %d %d %d\n", sample, alen, plen, ad_transfers, pt_transfers);
    fprintf(stim, "%016" PRIx64 "%016" PRIx64 " %016" PRIx64 "%016" PRIx64 "\n",
            LOADBYTES(key_nonce + 8, 8), LOADBYTES(key_nonce, 8),
            LOADBYTES(key_nonce + 24, 8), LOADBYTES(key_nonce + 16, 8));
    for (int transfer = 0; transfer < ad_transfers; ++transfer) {
      int bytes = alen - 16 * transfer;
      if (bytes > 16) bytes = 16;
      fprintf(stim, "%d %d ", bytes, transfer == ad_transfers - 1);
      emit_bus(stim, ad, 16 * transfer, bytes);
    }
    for (int transfer = 0; transfer < pt_transfers; ++transfer) {
      int bytes = plen - 16 * transfer;
      if (bytes > 16) bytes = 16;
      fprintf(stim, "%d %d ", bytes, transfer == pt_transfers - 1);
      emit_bus(stim, pt, 16 * transfer, bytes);
      emit_padded(stim, output, 16 * transfer, bytes);
    }
    fprintf(stim, "%016" PRIx64 "%016" PRIx64 "\n",
            LOADBYTES(output + plen + 8, 8), LOADBYTES(output + plen, 8));
    fprintf(expected, "%d %d %d ", sample, alen, plen + 16);
    for (int b = 0; b < plen + 16; ++b) fprintf(expected, "%02x", output[b]);
    fputc('\n', expected);
    total_ad += ad_transfers;
    total_pt += pt_transfers;
    total_perms += 2 + ad_ops + pt_ops;
  }
  int io_failed = ferror(stim) || ferror(expected);
  if (fclose(pairs) != 0 || fclose(stim) != 0 || fclose(expected) != 0 || io_failed) return 5;
  printf("[LAT_REFERENCE] CASES: %d\n[LAT_REFERENCE] AD_TRANSFERS: %ld\n"
         "[LAT_REFERENCE] PT_TRANSFERS: %ld\n[LAT_REFERENCE] PERMUTATIONS: %ld\n"
         "[LAT_REFERENCE] PASS\n", total, total_ad, total_pt, total_perms);
  return 0;
}
