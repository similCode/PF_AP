# Reporte — Programación Genética en Chapel

**Equipo 3 · Estudiante A** (implementación convencional de alto nivel)
Lenguaje: Chapel 2.10.0 (backend LLVM 18) · Código: `src/` · Pruebas: `test/`

---

## 1. Resumen

Se implementó un sistema completo de Programación Genética para regresión
simbólica: árboles de expresión con `+ - * / sqrt`, generación aleatoria
(`grow_full`, `grow_random`), clonación profunda, cruza y mutación (también
con protección de profundidad), el algoritmo GP con torneo binario y reemplazo
50/50 *steady-state*, y los dos benchmarks del manual.

La corrección se respalda con tres fuentes de evidencia independientes:

1. **33 pruebas unitarias** sobre los invariantes de cada parte.
2. **Un oráculo independiente en Python**, que reevalúa las expresiones exportadas y coincide en 1,109 árboles verificados, con un error relativo máximo de 4e-16.
3. **El rastreo de memoria del runtime de Chapel**, que reporta 0 fugas.

## 2. Arquitectura y decisiones de diseño

### 2.1 Jerarquía de clases (Parte 1)

```
                Node  (abstracta: expression, eval, evalBatch, clone, depth, size, collect)
        ┌────────┼─────────────┐
  NodeInternal  NodeVariable  NodeConstant
  op, left, right  variableIndex   value
```

* **Polimorfismo con métodos virtuales (`override`).** Cada tipo de nodo sabe evaluarse, imprimirse, clonarse y medirse, y una sola llamada sobre la raíz recorre todo el árbol recursivamente. Para agregar un operador basta con tocar `Operators.chpl` (enum, aridad, símbolo y semántica); el resto del sistema no cambia.
* **Propiedad exclusiva de los hijos (`owned Node?`).** Cada nodo es dueño único de sus hijos, así que es imposible que dos árboles compartan un subárbol, que es justo el error de "copia superficial" que advierte el manual. Al reemplazar o descartar un subárbol, su memoria se libera sola: no hay `delete` manual ni fugas.
* **`sqrt` es unaria**: su hijo derecho es `nil`. La profundidad sigue la convención del manual (raíz = 0).

### 2.2 Operadores genéticos (Partes 2 y 3)

Todos siguen el mismo esquema:

1. Clonar los padres.
2. Recolectar en preorden, en un solo recorrido O(n), un `NodeInfo` por nodo: padre, lado, nivel y altura del subárbol.
3. Elegir el punto o puntos de corte de manera uniforme.
4. Operar sobre la **ranura** `owned` que contiene al nodo (`slotOf`).

Intercambiar dos subárboles es `slotOf(p1,u) <=> slotOf(p2,v)`, en O(1): solo se mueven dos punteros. Así lo sugiere el manual ("swap subtree references").

**Cruza con profundidad protegida.** Si el subárbol `v` (altura h_v) se coloca donde estaba `u` (nivel l_u), sus hojas quedan a profundidad l_u + h_v. Por lo tanto, el par es válido si y solo si l_u + h_v ≤ max y l_v + h_u ≤ max. La condición es exacta, no una aproximación.

En lugar de probar pares al azar hasta acertar (lo que puede requerir muchos intentos cuando los árboles ya están cerca del límite), se elige `u` al azar y luego `v` **uniformemente entre los nodos compatibles con `u`**, con dos pasadas O(n) y sin memoria extra. El par raíz–raíz siempre es compatible, así que el procedimiento termina.

**Mutación con profundidad protegida.** El subárbol nuevo se genera con `grow_random(max − nivel(punto))`.

### 2.3 Evaluación vectorizada (Parte 1-C)

`fitness(tree, data)` es la versión literal del manual: llama a `eval(x_i)` por cada ejemplo, es decir, n·N llamadas virtuales. El GP usa `Evaluator.mse`, donde **cada nodo procesa todos los ejemplos en un ciclo contiguo**. Eso deja solo N llamadas virtuales por árbol, con ciclos internos simples que el compilador vectoriza con SIMD. Cada nivel del árbol usa un búfer de trabajo reutilizable, así que no hay asignaciones de memoria durante la evaluación.

El dataset se guarda por filas (para `eval(vector)`) y por columnas (para la versión vectorizada). Una prueba verifica que ambas versiones den resultados **idénticos bit a bit** en 300 árboles aleatorios.

### 2.4 Algoritmo GP (Parte 4-A) y el uso de ordenamiento

La población `P` se mantiene **siempre ordenada por fitness** (invariante comprobado en las pruebas). Esto simplifica tres pasos:

* **Torneo binario en O(1).** Entre los índices i y j gana `min(i, j)`, sin comparar fitness.
* **Reemplazo 50/50 = la etapa de mezcla de merge sort.** Se ordena solo la descendencia `Q` (O(N log N)) y luego se mezclan en O(N) la mejor mitad de `P` con la mejor mitad de `Q`. El resultado ya queda ordenado para la siguiente generación.
* **Elitismo implícito.** El mejor fitness nunca empeora.

Lo que se ordena es un arreglo de **índices** (*argsort*), no los árboles. El algoritmo es un **merge sort híbrido**: insertion sort en bloques de 16 y luego mezclas *bottom-up* sin recursión. Es estable y O(n log n) en el peor caso. La estabilidad, junto con un generador aleatorio propio (xoshiro256**), hace que cada ejecución sea **reproducible** con su semilla. Al reordenar la población solo se transfieren punteros `owned`, nunca se copian árboles.

### 2.5 Complejidad

| Operación | Tiempo | Memoria extra |
|---|---|---|
| `expression()`, `eval(x)`, `depth()`, `size()` | O(n) | O(h) pila |
| `fitness` / `Evaluator.mse` (m ejemplos) | O(n·m) | O(h·m) búferes reutilizables |
| `clone()` | O(n) | O(n) |
| `grow_full(d)` | O(b̄^d), con b̄ = 1.8 | O(nodos) |
| `crossover`, `mutation` y versiones protegidas | O(n_a + n_b) | O(n_a + n_b) |
| Torneo binario | **O(1)** (por el invariante) | — |
| Reemplazo 50/50 | O(N log N) por ordenar Q, más O(N) de mezcla | O(N) |
| Una generación | O(N·S·m) para evaluar, con S = tamaño medio | O(N·S) |

(n = nodos del árbol, h = profundidad, N = población.) Como `sqrt` tiene un solo hijo, el número medio de hijos por operador es b̄ = (4·2 + 1)/5 = 1.8. Un árbol completo de profundidad d tiene entonces ≈ (1.8^(d+1) − 1)/0.8 nodos, lo que coincide con lo medido (tabla 1).

## 3. Validación

| Evidencia | Resultado |
|---|---|
| Ejemplos del manual | `(x1 + (x2 * 0.5))` evaluado en [2, 3] da `3.5`; el MSE de la tabla da `0.6875` |
| `mason test` (33 pruebas) | Todas pasan (*debug* con revisión de límites, y `--fast`) |
| `grow_full` | Todas las hojas quedan a la profundidad exacta, en d = 0…8 |
| Clonación | Ningún nodo compartido (verificado por identidad de punteros) |
| Cruza | Los padres no cambian y el total de nodos se conserva en 500 cruzas |
| Profundidad protegida | 0 violaciones en miles de pruebas, contra violaciones frecuentes sin protección |
| GP | Población ordenada, fitness correctos, profundidad ≤ max y mejor fitness monótono; aprende `y = x1² + x2` |
| Oráculo en Python (`scripts/verify_dump.py`) | 500 + 300 + 300 árboles aleatorios y los 9 mejores individuos de 4-C: **0 diferencias** |
| Fugas de memoria (`--memLeaks --memStats`) | Al terminar quedan 0 bytes asignados (asignaciones = liberaciones) |

**Nota sobre punto flotante.** El build de *debug* coincide **bit a bit** con el oráculo de Python. En el build optimizado, Chapel marca las operaciones como `contract`, y LLVM fusiona `e += d*d` en una sola instrucción FMA (lo comprobamos en el IR generado). Eso produce diferencias de a lo más 4e-16 relativo, que son de redondeo y no de semántica. Por eso el verificador usa una tolerancia relativa de 1e-9. Dentro de un mismo build los resultados son deterministas.

## 4. Resultados de los benchmarks

**Hardware:** Intel Core i7-8650U @ 1.90 GHz, 8 GB de RAM, Linux (WSL2).
**Compilación:** `mason build --release` (`--fast`). Todo corre en **un solo hilo** (`CHPL_RT_NUM_THREADS_PER_LOCALE=1`), sin paralelismo.
Los datos crudos están en `results/`.

### 4.1 Benchmark de cruza (Parte 4-B)

Por cada profundidad se generan 10,000 árboles con `grow_full` y 2 variables. En cada una de las 5 repeticiones se cruzan los 5,000 pares disjuntos de una permutación aleatoria, así que cada árbol participa una vez. Solo se cronometra `crossover`: clonar ambos padres, recolectar los nodos e intercambiar.

**Tabla 1.**

| Profundidad | Nodos/árbol (medido) | Nodos (fórmula) | Generar 10k (s) | 5,000 cruzas (s) | ± std (s) | **µs por cruza** | ns por nodo clonado |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 7  | 135.9    | 136.6    | 0.047 | 0.0395 | 0.0020 | **7.90**   | 29.1 |
| 9  | 443.6    | 445.1    | 0.169 | 0.1236 | 0.0055 | **24.72**  | 27.9 |
| 10 | 797.2    | 802.1    | 0.283 | 0.2246 | 0.0059 | **44.93**  | 28.2 |
| 12 | 2,596.0  | 2,601.7  | 1.064 | 0.6846 | 0.0213 | **136.92** | 26.4 |
| 15 | 15,099.6 | 15,177.5 | 7.930 | 4.6163 | 0.0572 | **923.27** | 30.6 |

*Análisis:*

* **El costo es lineal en el número de nodos.** El tiempo por nodo clonado se mantiene entre 26 y 31 ns en todas las profundidades. Pasar de profundidad 7 a 15 multiplica el tamaño por 111 y el tiempo por 117, lo que confirma que la cruza es O(n). Lo domina la clonación (una asignación de memoria por nodo); el intercambio en sí es O(1).
* La desviación estándar entre repeticiones es pequeña (1–5%), así que la medición es estable.
* **Memoria.** Los 10,000 árboles de profundidad 15 (151 millones de nodos) ocupan 3.78 GB de RSS, unos 25 bytes por nodo: 32 B por nodo interno y 16 B por hoja. Gracias a la representación compacta cabe en una máquina de 8 GB.
* Liberar los hijos (fuera del cronómetro) cuesta aproximadamente lo mismo que crearlos. El tiempo de pared por repetición es ~1.9× el tiempo medido de cruza.

### 4.2 Benchmark del algoritmo completo (Parte 4-C)

Parámetros fijos: población 5,000, inicialización 100% `full` a la profundidad máxima, cruza/mutación 50/50, **50 generaciones** (255,000 evaluaciones por corrida) y `dataset3a` (961 ejemplos, 2 variables, varianza de y = 0.4657). Se usan 3 semillas (42, 43, 44) por profundidad.

**Tabla 2.**

| Profundidad máx. | Tiempo (s): s42 / s43 / s44 | **Tiempo medio (s)** | Mejor MSE: s42 / s43 / s44 | **Mejor MSE medio** | Mejor R² |
|---:|---|---:|---|---:|---:|
| 7  | 7.6 / 12.9 / 12.2    | **10.9 ± 2.9**   | 0.141 / 0.330 / 0.363 | **0.278 ± 0.120** | 0.70 |
| 9  | 14.4 / 33.2 / 34.3   | **27.3 ± 11.2**  | 0.336 / 0.410 / 0.392 | **0.379 ± 0.038** | 0.28 |
| 12 | 321.9 / 226.1 / 338.9 | **295.6 ± 60.8** | 0.466 / 0.281 / 0.477 | **0.408 ± 0.110** | 0.40 |

(R² = 1 − MSE/var(y), calculado con el mejor MSE de cada profundidad.)

*Análisis:*

* **El tiempo crece con el tamaño de los árboles, no con la profundidad en sí.** Con profundidad 12, la población se mantuvo cerca de 3,000 nodos por árbol durante las 50 generaciones (el árbol completo inicial tiene ~2,600), y cada generación tarda ~6 s. Con profundidades 7 y 9, el tamaño medio cayó rápidamente (con profundidad 7 y semilla 42, en la generación 10 el mejor individuo era una constante), y después la población reconstruyó estructura con 30–130 nodos. Por eso ir de 7 a 12 multiplica el tiempo ~27×.
* **Rendimiento de la evaluación.** En la corrida 12/s42 se evaluaron ~255,000 árboles × ~2,800 nodos × 961 ejemplos ≈ 6.9·10¹¹ operaciones nodo-ejemplo en 322 s, unos **2.1·10⁹ por segundo en un solo hilo**, gracias a la evaluación vectorizada.
* **Más profundidad no dio mejor fitness en 50 generaciones.** El mejor resultado fue con profundidad 7 (MSE 0.141, R² = 0.70). Los árboles completos grandes empiezan con fitness enormes (mediana inicial de 10²⁶ con profundidad 7 y de 10⁷² con profundidad 12, por las divisiones protegidas entre ε), y el espacio de búsqueda crece exponencialmente. Con el mismo número de generaciones, la población profunda avanza menos. Es un ejemplo del costo de *bloat*: más tiempo por generación sin mejor resultado.
* La varianza entre semillas es alta (p. ej. MSE de 0.141 a 0.363 con profundidad 7), lo normal en un algoritmo estocástico. Para conclusiones más firmes harían falta más semillas o más generaciones.
* La memoria máxima del benchmark completo fue de 0.92 GB.

## 5. Conclusiones

* La implementación cubre las cuatro partes del manual y sus requisitos técnicos: operadores protegidos con ε = 1e-12, raíz a profundidad 0, constantes en [−1, 1] y un solo hilo.
* Cada decisión de estructura de datos reduce una complejidad concreta:
  * La propiedad `owned` de los hijos garantiza copias profundas y elimina las fugas.
  * Las ranuras (`slotOf`) hacen que el intercambio de subárboles sea O(1).
  * El invariante de población ordenada vuelve el torneo O(1) y el reemplazo una mezcla O(N).
  * La evaluación por columnas reduce las llamadas virtuales de n·N a N.
* Los benchmarks confirman experimentalmente el análisis: la cruza es lineal en los nodos (~28 ns por nodo clonado), y el costo del GP está dominado por el tamaño de los árboles evaluados.
* El formato de expresión común, el modo `eval` y el verificador en Python permiten comparar las implementaciones A, B y C del equipo **por su comportamiento** (expresión, evaluación, MSE y profundidad), sin depender de su representación interna, como pide la Parte 5-B.

## 6. Reproducción

```bash
mason build --release
mason test --show                 # 33 pruebas
scripts/run_benchmarks.sh         # benchmarks 4-B y 4-C, y verificación con el oráculo
```

El proyecto se desarrolló con ayuda de un agente de IA (Claude Code), como pide la dinámica del curso. El diseño, las pruebas y los resultados se revisaron y validaron con la evidencia descrita en la sección 3.
