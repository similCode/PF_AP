/*
  Generador de números pseudoaleatorios propio: xoshiro256** con semilla
  derivada mediante SplitMix64.

  ¿Por qué no usar el módulo ``Random`` de Chapel?
    * Es determinista y portable: con la misma semilla produce exactamente la
      misma secuencia en cualquier lenguaje (C, C++, Rust...), lo que facilita
      la verificación cruzada con las implementaciones B y C del equipo.
    * Es muy rápido (unas pocas operaciones de bits por número) y su estado es
      un simple ``record`` de 4 enteros de 64 bits, sin asignaciones de memoria.

  Referencia: D. Blackman, S. Vigna, "Scrambled Linear Pseudorandom Number
  Generators", ACM TOMS 2021.  https://prng.di.unimi.it/
*/
module RandomGen {

  /* Rotación circular a la izquierda de 64 bits. */
  private inline proc rotl(x: uint(64), k: int): uint(64) {
    return (x << k) | (x >> (64 - k));
  }

  /* Un paso de SplitMix64; se usa solo para expandir la semilla. */
  private inline proc splitmix64(ref state: uint(64)): uint(64) {
    state += 0x9E3779B97F4A7C15;
    var z = state;
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EB;
    return z ^ (z >> 31);
  }

  /* Estado del generador. Se pasa siempre por referencia (``ref rng``). */
  record Rng {
    var s0, s1, s2, s3: uint(64);

    /* Crea un generador a partir de una semilla entera. */
    proc init(seed: int = 42) {
      var sm = seed: uint(64);
      this.s0 = splitmix64(sm);
      this.s1 = splitmix64(sm);
      this.s2 = splitmix64(sm);
      this.s3 = splitmix64(sm);
    }

    /* Siguiente entero sin signo de 64 bits (xoshiro256**). */
    inline proc ref nextU64(): uint(64) {
      const result = rotl(s1 * 5, 7) * 9;
      const t = s1 << 17;
      s2 ^= s0;
      s3 ^= s1;
      s1 ^= s2;
      s0 ^= s3;
      s2 ^= t;
      s3 = rotl(s3, 45);
      return result;
    }

    /* Real uniforme en [0, 1) con 53 bits de precisión. */
    inline proc ref uniform(): real {
      return (nextU64() >> 11): real * (1.0 / 9007199254740992.0);
    }

    /* Real uniforme en [lo, hi). */
    inline proc ref uniform(lo: real, hi: real): real {
      return lo + (hi - lo) * uniform();
    }

    /* Entero uniforme en [0, n).  Requiere n > 0. */
    inline proc ref nextInt(n: int): int {
      return (nextU64() % (n: uint(64))): int;
    }

    /* Devuelve ``true`` con probabilidad p. */
    inline proc ref coin(p: real = 0.5): bool {
      return uniform() < p;
    }
  }
}
