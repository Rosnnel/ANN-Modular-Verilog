# ANN modular en Verilog

Una red **5 → 10 → 1** de punto fijo con diez neuronas ReLU en paralelo. Cada transacción captura cinco entradas, calcula la capa oculta y registra una salida lineal convertida a una cuenta entera. Se puede seguir cada etapa en el simulador, desde el primer pulso de `StartANN` hasta `ANNReady`.

```mermaid
flowchart LR
    A["Referencia, muestra y realimentación"] --> I["5 registros de entrada"]
    I --> M["50 productos en paralelo"]
    M --> H["Sumas, sesgo y 10 ReLU"]
    H --> O["10 productos y suma lineal"]
    O --> R["Redondeo y límites"]
    R --> D["DataOut"]
```

## Ejecutar el ejemplo

Con Python 3, Make e Icarus Verilog con soporte SystemVerilog, desde la raíz ejecuta

```sh
make test
```

El resultado esperado es `PASS ANN 260 cases | 10 cycles | reset and busy`. Para generar únicamente las memorias sintéticas y los vectores usa `make demo`. Los resultados quedan en `build/`. Ejecuta las herramientas desde la raíz para resolver las rutas de las memorias.

## Cómo se reparte el cálculo

| Flancos desde la aceptación | Módulos | Operación |
|---|---|---|
| 0 | [Capa de entrada](rtl/ANNInputLayer.v) y [registro](rtl/ANNInputNeuron.v) | Guarda tres muestras de error y dos de realimentación. |
| 1 a 4 | [Capa oculta](rtl/ANNHiddenLayer.v) y [neurona ReLU](rtl/ANNHiddenNeuronReLU.v) | Calcula productos simultáneos, alinea el sesgo y redondea al activar. |
| 5 a 9 | [Capa de salida](rtl/ANNOutputLayer.v) y [neurona lineal](rtl/ANNOutputNeuronLinear.v) | Reduce los diez productos en un árbol de sumas y cuantiza. |
| 10 | [Controlador](rtl/ANNController.v) | Actualiza la salida y vuelve al estado disponible. |

El controlador acepta una muestra en un flanco ascendente con `StartANN` y `ANNReady` activos. Los pulsos durante el cálculo se ignoran. El resultado está disponible diez ciclos después y la siguiente captura puede ocurrir en el flanco 11. El reset es asíncrono y activo en alto. La configuración del ejemplo usa 18 bits con signo y 12 bits fraccionarios.

## Un experimento reproducible

El [generador](sim/demo.py) crea coeficientes a mano a partir de potencias de dos. Cada par de neuronas calcula las dos partes de una diferencia con signo. La igualdad `ReLU(x) − ReLU(−x) = x` permite comprobar la red mediante una expresión afín independiente. El [banco](sim/ANNController_TB.sv) compara cada salida, comprueba los dos límites, altera las entradas durante el cálculo y reinicia a mitad de una transacción.

| Referencia | Muestra | Realimentación | Salida esperada en secuencia |
|---:|---:|---:|---:|
| 0 | 0 | 0 | 144 |
| 1023 | 0 | 624 | 593 |
| 0 | 1023 | 0 | 0 |
| 512 | 512 | 312 | 593 |

Los valores dependen del historial. Para reproducir la tabla hay que aplicar los cuatro casos en ese orden tras el reset. Los árboles de suma tienen dimensiones fijas para cinco y diez términos.

La edición muestra la arquitectura de inferencia. Los coeficientes sirven exclusivamente para simulación didáctica. No se incluye un modelo entrenado. Evita conectar este ejemplo a una etapa de potencia.

## Autoría y permisos

Diseño de Rosnnel Moncada. En esta edición se adaptaron las rutas de las memorias y se añadieron una referencia matemática y un banco de pruebas. [Licencia de estudio individual](LICENSE). La docencia institucional que requiere autorización tiene licencia de pago. El uso comercial se acuerda por separado.
