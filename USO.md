# Cómo correr el proyecto

## 1. Compilar (solo una vez)

```bash
cd ~/PF_AP
mason build --release
```

Esto crea el ejecutable `target/release/PF_AP`.

## 2. Correr

El programa recibe **dos archivos**: primero los parámetros (JSON) y después los datos (CSV).

```bash
./target/release/PF_AP params.json docs/dataset3a.csv
```

## 3. Archivo de parámetros (JSON)

Ejemplo (`params.json`):

```json
{
  "popSize": 1000,
  "maxDepth": 6,
  "generations": 30,
  "seed": 42
}
```

| Parámetro | Qué es | Por defecto |
|---|---|---|
| `popSize` | Tamaño de la población | 5000 |
| `maxDepth` | Profundidad máxima de los árboles | 7 |
| `generations` | Número de generaciones | 50 |
| `seed` | Semilla (mismo número = mismo resultado) | 42 |
| `crossoverProb` | Probabilidad de cruza (el resto es mutación) | 0.5 |
| `initMethod` | Cómo se crea la población: `full`, `grow` o `ramped` | full |

Si no pones un parámetro, se usa el valor por defecto.

## 4. Archivo de datos (CSV)

Cada fila es un ejemplo. Las primeras columnas son las variables (x1, x2, ...)
y la **última columna** es el valor que se quiere predecir (y).

## 5. Qué se ve en pantalla

En cada generación, una barra de progreso con el mejor MSE hasta el momento:

```
[##########--------------------]  33%  gen   10/30  mejor MSE = 4.6e-01  (0.19s)
```

Al final, la mejor fórmula encontrada, el **MSE final** y el **tiempo** total.

## 6. Archivo de salida

Al terminar se crea `outputs.csv` (en la carpeta donde corriste el programa):
son los mismos datos de entrada más una columna `prediccion` con lo que
calcula la mejor fórmula.

```
x1,x2,y,prediccion
-5.0,-5.0,0.708861...,-0.32149...
```
