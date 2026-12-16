#!/usr/bin/env bash
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1
project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"
source sim/lib/common.sh
init_run latency_long

bash sim/prepare_reference.sh
reference_repo="$project_dir/sim/reference/ascon-c"
aead128_dir="$reference_repo/crypto_aead/asconaead128/ref"
v12_revision=b359dc54e323608008d859d54158570437a40425 # ascon-c v1.2.8
v12_path=crypto_aead/ascon128v12/ref
mkdir -p "$run_dir/reference_v12"
git -C "$reference_repo" archive "$v12_revision" "$v12_path" tests/crypto_aead.h |
  tar -xf - -C "$run_dir/reference_v12"
v12_dir="$run_dir/reference_v12/$v12_path"

cd "$run_dir"
gcc -O2 -shared -fPIC -std=c99 -Wall -Wextra -Werror \
  -I"$v12_dir" -I"$run_dir/reference_v12/tests" \
  "$v12_dir/aead.c" -o reference_v12.so
python3 "$project_dir/sim/tools/latency_long.py" prepare "$project_dir" "$run_dir"
gcc -O2 -std=c99 -Wall -Wextra -Werror -DASCON_PRINT_STATE \
  -I"$aead128_dir" -I"$reference_repo/tests" \
  latency_reference.c "$aead128_dir/aead.c" -o latency_reference
./latency_reference pairs.txt latency_aead128_stim.txt latency_aead128_expected.txt

vcs -full64 -sverilog -timescale=1ns/1ps -top ascon_latency_tb \
  "+incdir+$project_dir/src" "+incdir+$run_dir" \
  "$project_dir/src/includes.sv" ascon_latency_tb.sv \
  -Mdir=csrc_v12 -o simv_v12 -l compile_v12.log
./simv_v12 +EAGER_AD +OUT=latency_v12.txt -l simulation_v12.log
grep -Fxq '[LAT_V12] AD_MODE: EAGER' simulation_v12.log
grep -Fxq '[LAT_V12] PASS' simulation_v12.log

vcs -full64 -sverilog -timescale=1ns/1ps -top ascon_aead128_latency_tb \
  "+incdir+$project_dir/src" "$project_dir/src/includes.sv" ascon_aead128_latency_tb.sv \
  -Mdir=csrc_aead128 -o simv_aead128 -l compile_aead128.log
./simv_aead128 +LABEL=LAT_LONG -l simulation_aead128.log
grep -Fxq '[LAT_LONG] PASS' simulation_aead128.log

python3 "$project_dir/sim/tools/latency_long.py" collect "$run_dir"
sha256sum pairs.txt test_vectors.sv ascon_latency_tb.sv ascon_aead128_latency_tb.sv \
  latency_reference.c latency_v12.txt latency_aead128.txt \
  latency_aead128_actual.txt latency_aead128_expected.txt latency_long.csv > SHA256SUMS
