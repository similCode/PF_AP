
```bash
wsl.exe -e bash -lc "cd ~/PF_AP && <comando>"
```


```bash
mason build --release
```

Deja listo `target/release/PF_AP` para que ningún comando de la demo tarde
tiempo de compilación, solo de ejecución.

---

## Cheat sheet para la exposición

Ordenado por qué tan probable es que el profesor lo pida.

### 1. Que compila y corre, mostrando las partes del manual

```bash
./target/release/PF_AP
```

Sin `--mode`, corre el modo `demo` (por defecto): recorre las Partes 1 a 3
con ejemplos concretos del manual (`(x1 + (x2 * 0.5)) = 3.5`, el MSE de la
tabla, cruza, mutación, protección de profundidad).

### 2. Las 33 pruebas pasando en vivo

```bash
mason test --show
```

~84 segundos. Evidencia rápida y contundente de corrección.

### 3. El GP corriendo de verdad, generación por generación

Versión chica (corre en menos de un segundo, se ve el `best` bajar):

```bash
./target/release/PF_AP --mode=gp --data=docs/dataset3a.csv --popSize=200 --maxDepth=5 --generations=15 --logEvery=1
```

Versión "de competencia" (tarda más — ~10 a 30 s según la profundidad):

```bash
./target/release/PF_AP --mode=gp --data=docs/dataset3a.csv --popSize=5000 --maxDepth=9 --generations=50 --logEvery=5
```

### 4. Evaluar una expresión que el profesor dicte (Parte 5-B)

```bash
./target/release/PF_AP --mode=eval --expr="(x1 + (x2 * 0.5))" --data=docs/dataset2.csv
```

Cambia `--expr="..."` por lo que te pida, al vuelo.

### 5. Verificación cruzada con el oráculo en Python

```bash
./target/release/PF_AP --mode=dump --count=200 --outFile=results/dump_demo.csv
python3 scripts/verify_dump.py results/dump_demo.csv docs/dataset3a.csv
```

Dos implementaciones independientes (Chapel y Python) coincidiendo.

### 6. Que no hay fugas de memoria

```bash
./target/release/PF_AP --mode=gp --popSize=300 --generations=10 --logEvery=0 --memLeaks --memStats
```

Busca `Allocated Now: 0` en la salida.

### 7. Que es reproducible (determinismo)

Corre el mismo comando dos veces con la misma semilla y compara que
"Mejor individuo" y "MSE" salgan idénticos:

```bash
./target/release/PF_AP --mode=gp --data=docs/dataset3a.csv --popSize=100 --maxDepth=5 --generations=10 --seed=7 --logEvery=0
```

### 8. Que generaliza a distinto número de variables

```bash
./target/release/PF_AP --mode=gp --data=docs/dataset1a.csv --popSize=200 --maxDepth=5 --generations=15
```

`dataset1a.csv` tiene 1 variable; `dataset2.csv`/`dataset3a.csv` tienen 2.

---

## Si pregunta por qué no usas varios hilos

Las reglas de la competencia (correo del profesor, Partes 4-B/5) exigen un
solo hilo. Los benchmarks del proyecto se corrieron a propósito con:

```bash
export CHPL_RT_NUM_THREADS_PER_LOCALE=1
```

## Reproducir los benchmarks completos del manual

```bash
scripts/run_benchmarks.sh
```

Compila, corre los benchmarks de cruza (4-B) y del GP completo (4-C), y
verifica 500 árboles contra el oráculo — deja todo en `results/`. Tarda
varios minutos; no es para correr en vivo durante la exposición.

## Referencia completa de modos y opciones

Ver [`README.md`](README.md) para la tabla completa de los 6 modos
(`demo`, `gp`, `bench-crossover`, `bench-gp`, `eval`, `dump`) y todas las
opciones de línea de comandos (`--popSize`, `--maxDepth`, `--initMethod`,
`--crossoverProb`, etc.).
