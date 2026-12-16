# Compila a referência v1.2 fixada para gerar vetores de teste no diretório da execução.
build_reference_v12() {
  local output="$1" reference_repo="$project_dir/sim/reference/ascon-c"
  local revision=b359dc54e323608008d859d54158570437a40425 # ascon-c v1.2.8
  local path=crypto_aead/ascon128v12/ref
  mkdir -p "$output/reference_v12"
  git -C "$reference_repo" archive "$revision" "$path" tests/crypto_aead.h |
    tar -xf - -C "$output/reference_v12"
  gcc -O2 -shared -fPIC -std=c99 -Wall -Wextra -Werror \
    -I"$output/reference_v12/$path" -I"$output/reference_v12/tests" \
    "$output/reference_v12/$path/aead.c" -o "$output/reference_v12.so"
}
