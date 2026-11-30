#!/usr/bin/env bash
# Reproduce los benchmarks del manual (Partes 4-B y 4-C) y la verificación.
# Uso:  scripts/run_benchmarks.sh            (desde la raíz del proyecto)
set -euo pipefail
cd "$(dirname "$0")/.."

# Un solo hilo, como exigen las reglas de la competencia.
export CHPL_RT_NUM_THREADS_PER_LOCALE=1

mason build --release
BIN=./target/release/PF_AP
mkdir -p results

echo "== Parte 4-B: benchmark de cruza (10,000 árboles; profundidades 7, 9, 10, 12, 15)"
$BIN --mode=bench-crossover --numTrees=10000 --reps=5 \
     --outFile=results/bench_crossover.csv | tee results/bench_crossover.log

echo "== Parte 4-C: benchmark del GP completo (N=5000, full, 50/50; profundidades 7, 9, 12)"
$BIN --mode=bench-gp --data=docs/dataset3a.csv --popSize=5000 --generations=50 \
     --reps=3 --logEvery=5 --outFile=results/bench_gp.csv | tee results/bench_gp.log

echo "== Verificación cruzada contra el oráculo en Python"
$BIN --mode=dump --count=500 --outFile=results/dump_trees.csv
python3 scripts/verify_dump.py results/dump_trees.csv docs/dataset3a.csv
python3 scripts/verify_dump.py results/bench_gp.csv docs/dataset3a.csv \
    --expr-col best_expression --mse-col best_fitness \
    --depth-col best_depth --size-col best_size
