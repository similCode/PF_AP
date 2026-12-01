# PF_AP — Programación Genética en Chapel

Proyecto final de **Algoritmia y Programación**.
**Equipo 3 · Estudiante A**: implementación *convencional* de alto nivel en
[Chapel](https://chapel-lang.org/) 2.10, orientada a objetos.

Es un sistema de **Programación Genética (GP)** para regresión simbólica.
Cada individuo es un árbol de expresión (operadores `+ - * / sqrt`, variables
`x1…xn` y constantes en `[-1, 1]`) que evoluciona por selección, cruza y
mutación hasta minimizar el error cuadrático medio (MSE) sobre un dataset.

| Parte del manual | Dónde está |
|---|---|
| 1-A Clases del árbol | `src/Nodes.chpl`: `Node`, `NodeInternal`, `NodeVariable`, `NodeConstant` |
| 1-B Métodos recursivos | `expression()`, `eval(vector)` (+ `evalBatch`, `clone`, `depth`, `size`) |
| 1-C Fitness MSE | `src/Fitness.chpl`: `fitness(tree, data)` y `Evaluator.mse` (vectorizado) |
| 2-A Árboles aleatorios | `src/TreeGen.chpl`: `grow_random(depth, nvars)`, `grow_full(depth, nvars)` |
| 2-B Clonación | `clone(tree)`: copia profunda (`src/GeneticOps.chpl`) |
| 2-C Cruza | `crossover(a, b)` |
| 3-A Mutación | `mutation(tree)` |
| 3-B Cruza con profundidad protegida | `depth_protected_crossover(a, b, max_depth)` |
| 3-C Mutación con profundidad protegida | `depth_protected_mutation(tree, max_depth)` |
| 4-A GP completo | `src/GP.chpl`: `full_gp(data, params)` / clase `GPEngine` |
| 4-B Benchmark de cruza | `src/Benchmark.chpl`: `benchCrossover` → `results/bench_crossover.csv` |
| 4-C Benchmark del GP | `benchGP` → `results/bench_gp.csv` |
| Validación / pruebas | `test/*.chpl` (33 pruebas) y `scripts/verify_dump.py` (oráculo en Python) |
| Reporte | [`REPORTE.md`](REPORTE.md) |

## Requisitos

* Chapel 2.10 (`chpl` y `mason` en el `PATH`).
* Python 3, solo para el verificador `scripts/verify_dump.py` (sin dependencias).

## Uso rápido

```bash
mason build --release
./target/release/PF_AP params.json docs/dataset3a.csv   # ver USO.md
```

## Compilar y ejecutar

```bash
mason build --release            # binario optimizado en target/release/PF_AP
./target/release/PF_AP           # modo demo: recorre las Partes 1 a 4 con los ejemplos del manual
```

`mason build` (sin `--release`) compila la versión de depuración en
`target/debug/PF_AP`, con revisión de límites de arreglos.

### Modos (`--mode=`)

| Modo | Qué hace |
|---|---|
| `demo` (por defecto) | Muestra paso a paso cada parte del manual |
| `gp` | Corre el algoritmo GP sobre `--data` |
| `bench-crossover` | Benchmark de cruza (Parte 4-B) |
| `bench-gp` | Benchmark del GP completo (Parte 4-C) |
| `eval` | Evalúa la expresión `--expr="..."` sobre `--data` (verificación cruzada) |
| `dump` | Guarda `--count` árboles aleatorios con su profundidad, tamaño y MSE en CSV |

### Opciones principales

| Opción | Valor por defecto | Significado |
|---|---|---|
| `--data` | `docs/dataset3a.csv` | CSV: columnas `x1,…,xd,y` |
| `--seed` | `42` | Semilla del generador aleatorio |
| `--popSize` | `5000` | Tamaño de la población N |
| `--maxDepth` | `7` | Profundidad máxima de los árboles |
| `--initMethod` | `full` | `full`, `grow` o `ramped` (half-and-half) |
| `--initDepth` | `-1` | Profundidad inicial (`-1` = `maxDepth`) |
| `--generations` | `50` | Generaciones (condición de paro) |
| `--crossoverProb` | `0.5` | Probabilidad de cruza; el resto es mutación |
| `--targetFitness` | `0.0` | También se para si el mejor MSE llega a este valor |
| `--logEvery` | `1` | Imprime el progreso cada k generaciones (0 = nunca) |
| `--depths` | según el modo | Profundidades del benchmark, p. ej. `7,9,12` |
| `--numTrees` | `10000` | Árboles por profundidad en `bench-crossover` |
| `--reps` | `3` | Repeticiones de cada benchmark |
| `--outFile` | `results/...` | CSV de salida de los benchmarks / `dump` |

Ejemplos:

```bash
./target/release/PF_AP --mode=gp --data=docs/dataset3a.csv --maxDepth=9 --generations=100
./target/release/PF_AP --mode=gp --data=docs/dataset1a.csv --popSize=1000 --initMethod=ramped
./target/release/PF_AP --mode=eval --expr="(x1 + (x2 * 0.5))" --data=docs/dataset2.csv
```

## Pruebas

```bash
mason test --show
```

Son 33 pruebas unitarias (módulo `UnitTest`) que cubren cada parte del manual:

* **Parte 1**: los ejemplos del manual (`(x1 + (x2 * 0.5))` → `3.5`, MSE de la tabla = `0.6875`), operadores protegidos, NaN → +∞, y que la evaluación vectorizada da **exactamente** lo mismo que `eval(vector)` en 300 árboles aleatorios.
* **Parte 2**: `grow_full` deja todas las hojas a la profundidad exacta, `grow_random` respeta el límite, las constantes están en `[-1, 1]`, aparecen los 5 operadores y todas las variables, y las variables pueden repetirse o faltar.
* **Clonación**: copia profunda (ningún nodo es compartido, verificado por identidad de punteros).
* **Cruza y mutación**: los padres no cambian, la cruza conserva el número total de nodos, y la cruza "a mano" reproduce la figura del manual.
* **Profundidad protegida**: miles de cruzas y mutaciones nunca exceden `max_depth`, mientras que la cruza sin protección sí lo hace.
* **Ordenamiento**: merge sort correcto, estable, con NaN al final.
* **GP**: la población queda siempre ordenada, sus fitness son correctos, ningún árbol excede `max_depth`, el mejor fitness nunca empeora, la ejecución es determinista y el GP aprende `y = x1² + x2`.

Además, el runtime de Chapel confirma que **no hay fugas de memoria**:

```bash
./target/release/PF_AP --mode=gp --popSize=300 --generations=10 --logEvery=0 --memLeaks --memStats
# memStats: Allocated Now: 0   (Sum of Allocations == Sum of Frees)
```

## Benchmarks

```bash
scripts/run_benchmarks.sh
```

Corre los dos benchmarks del manual en un solo hilo
(`CHPL_RT_NUM_THREADS_PER_LOCALE=1`) y deja los CSV en `results/`.
Las cifras y su análisis están en [`REPORTE.md`](REPORTE.md).

* **Cruza (4-B)**: se generan 10,000 árboles completos por profundidad (7, 9, 10, 12, 15). En cada una de 5 repeticiones se barajan y se cruzan los 5,000 pares disjuntos, de modo que cada árbol participa una vez. Solo se cronometra la llamada a `crossover` (clonar, elegir puntos de corte e intercambiar).
* **GP completo (4-C)**: N = 5000, inicialización 100% `full`, cruza/mutación 50/50, 50 generaciones, profundidades máximas 7, 9 y 12, y 3 semillas por profundidad, sobre `docs/dataset3a.csv`.

## Verificación cruzada con el equipo (Parte 5-B)

Para comparar las implementaciones A, B y C sin importar su representación
interna, todas pueden exportar sus árboles en el mismo formato de texto:

```
expr := "(" expr " " op " " expr ")" | "sqrt(" expr ")" | "x<k>" | número      op := + - * /
```

* `--mode=dump` genera árboles y escribe `id,depth,size,mse,expression`.
* `--mode=eval --expr="..."` carga una expresión producida por *otra* implementación y reporta su profundidad, tamaño y MSE.
* `scripts/verify_dump.py DUMP.csv DATASET.csv` vuelve a evaluar cada expresión en Python, de forma independiente, y compara profundidad, tamaño y MSE. Sirve para cualquier implementación que produzca ese CSV.

```bash
./target/release/PF_AP --mode=dump --count=500 --outFile=results/dump_trees.csv
python3 scripts/verify_dump.py results/dump_trees.csv docs/dataset3a.csv
```

### Convenciones comunes

* División protegida `a / (|b| < 1e-12 ? 1e-12 : b)`; raíz protegida `sqrt(max(x, 0))`, con `max(NaN, 0) = 0` (como `fmax` de C).
* La raíz está a profundidad 0, y `depth()` es la profundidad de la hoja más profunda.
* Un MSE NaN se considera +∞ (el peor).
* Las constantes se imprimen con el mínimo de dígitos que permite releerlas **exactamente**.
* Generador aleatorio: xoshiro256** con semilla vía SplitMix64 (`src/RandomGen.chpl`), fácil de portar a C/Rust si se quieren secuencias idénticas.

## Estructura

```
src/
  PF_AP.chpl        programa principal (modos y opciones de línea de comandos)
  Nodes.chpl        jerarquía de nodos y métodos recursivos        (Parte 1)
  Operators.chpl    operadores y versiones protegidas
  Data.chpl         lectura de CSV, dataset por filas y por columnas
  Fitness.chpl      MSE literal y evaluador vectorizado             (Parte 1-C)
  TreeGen.chpl      grow_full / grow_random / ramped                (Parte 2-A)
  GeneticOps.chpl   clone, cruza, mutación y versiones protegidas   (Partes 2-3)
  Sorting.chpl      merge sort híbrido y estable de índices
  GP.chpl           algoritmo GP completo                           (Parte 4-A)
  Benchmark.chpl    benchmarks de cruza y de GP                     (Partes 4-B/C)
  ExprParser.chpl   parser de expresiones (texto → árbol)
  RandomGen.chpl    generador xoshiro256**
test/               pruebas unitarias (mason test)
scripts/            run_benchmarks.sh, verify_dump.py
results/            CSV y logs de los benchmarks
docs/               datasets del curso
```
