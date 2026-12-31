# Arquitectura modular de una red neuronal artificial en Verilog

ANN Modular es una arquitectura de red neuronal artificial descrita en Verilog que permite estudiar la implementación de las neuronas en punto fijo y el procesamiento en paralelo de sus entradas. La red implementada tiene cinco entradas, una capa oculta de diez neuronas con función de activación ReLU y una neurona de salida con función lineal.

La descripción se organizó de manera que se pueda estudiar por separado el funcionamiento de una neurona, la conexión de varias neuronas para conformar una capa y la secuencia de operaciones que se requiere para obtener una salida de la red. En la figura se indica en qué parte del recorrido se realizan simultáneamente las multiplicaciones y en cuáles se almacenan los resultados parciales.

```mermaid
flowchart LR
    A["Referencia, muestra y realimentación"] --> I["5 registros de entrada"]
    I --> M["50 productos en paralelo"]
    M --> H["Sumas, sesgo y 10 ReLU"]
    H --> O["10 productos y suma lineal"]
    O --> R["Redondeo y límites"]
    R --> D["DataOut"]
```

## Datos de entrada

Para esta implementación se seleccionaron cinco datos que se utilizan en aplicaciones de control digital. Los tres primeros corresponden al error actual y a los errores de los dos instantes de muestreo anteriores. Los dos restantes corresponden a los últimos valores de la señal de realimentación.

En la [capa de entrada](rtl/ANNInputLayer.v) se obtiene el error restando la medida de la referencia. Si la referencia se mantiene en 100 y el valor medido es 95, el error es de cinco unidades. Con una medida anterior de 90, el error se ha reducido de diez a cinco. Si la medida anterior era de 98, el error ha aumentado de dos a cinco. Al conservar las muestras anteriores se pueden distinguir estas dos condiciones aunque el error actual sea el mismo.

Al aceptar una muestra, `DutyFeedback` contiene el valor de la acción que ya se aplicó al sistema. El dato que se había conservado en el registro corresponde a la acción anterior. El historial se actualiza una sola vez por muestra, independientemente de la cantidad de ciclos que se utilicen en el cálculo.

## Implementación de las neuronas

Cada neurona de la [capa oculta](rtl/ANNHiddenLayer.v) multiplica las cinco entradas por sus respectivos pesos, suma los productos y adiciona el sesgo. Al distribuir las mismas entradas entre las diez neuronas se dispone de los datos necesarios para calcular los cincuenta productos en paralelo. En cada neurona se suman por parejas los cinco productos y el sesgo, de manera que en la primera etapa de suma se obtienen tres resultados parciales.

Los datos se representan con 18 bits con signo, de los cuales 12 corresponden a la parte fraccionaria. Como el producto conserva 24 bits fraccionarios, el sesgo se desplaza doce posiciones a la izquierda antes de efectuar la suma. Al finalizar se redondea el resultado y se aplica la función de activación ReLU, que asigna cero a los valores negativos.

Las diez salidas de la capa oculta se utilizan como entradas de la neurona de salida. En esta última se calculan diez productos y se reduce el número de sumas pendientes en cada etapa hasta obtener un solo resultado.

## Secuencia de cálculo

El [controlador](rtl/ANNController.v) inicia una operación en el flanco de reloj en el cual coinciden la solicitud `StartANN` y la indicación de disponibilidad `ANNReady`. Tomando este flanco como origen, la distribución de las operaciones es la siguiente.

| Flancos desde la aceptación | Módulos | Operación |
|---|---|---|
| 0 | [Capa de entrada](rtl/ANNInputLayer.v) y [registro](rtl/ANNInputNeuron.v) | Guarda tres muestras de error y dos de realimentación. |
| 1 a 4 | [Capa oculta](rtl/ANNHiddenLayer.v) y [neurona ReLU](rtl/ANNHiddenNeuronReLU.v) | Calcula productos simultáneos, alinea el sesgo y redondea al activar. |
| 5 a 9 | [Capa de salida](rtl/ANNOutputLayer.v) y [neurona lineal](rtl/ANNOutputNeuronLinear.v) | Reduce los diez productos en un árbol de sumas y cuantiza. |
| 10 | [Controlador](rtl/ANNController.v) | Actualiza la salida y vuelve al estado disponible. |

La salida se actualiza diez ciclos después de la captura. Durante este intervalo se ignoran las solicitudes adicionales. La siguiente muestra puede aceptarse en el flanco 11. Esta distinción permite determinar tanto la latencia de la red como el intervalo mínimo entre dos muestras consecutivas.

## Verificación de la arquitectura

Para comprobar los resultados se utiliza una propiedad de la función de activación. La diferencia entre `ReLU(x)` y `ReLU(−x)` es igual a `x`. El [generador de coeficientes](sim/demo.py) asigna dos neuronas a cada entrada, lo cual permite calcular el resultado esperado mediante una expresión afín independiente del circuito de sumadores.

Desde la raíz del repositorio se ejecuta `make test` con Python 3, Make e Icarus Verilog instalados. El [banco de pruebas](sim/ANNController_TB.sv) aplica inicialmente los cuatro casos de la tabla. El orden es importante debido a que parte de los datos utilizados en cada cálculo provienen de las muestras anteriores.

| Referencia | Muestra | Realimentación | Salida esperada en secuencia |
|---:|---:|---:|---:|
| 0 | 0 | 0 | 144 |
| 1023 | 0 | 624 | 593 |
| 0 | 1023 | 0 | 0 |
| 512 | 512 | 312 | 593 |

Se comprueban 260 transacciones, incluyendo la saturación de la salida y el reinicio durante una operación. El mensaje de comprobación es `PASS ANN 260 cases | 10 cycles | reset and busy`. Con `make demo` se generan únicamente las memorias y los vectores de prueba en `build/demo/`.

Los coeficientes del ejemplo se utilizan exclusivamente para comprobar la arquitectura de inferencia en simulación. El ejemplo no debe conectarse a una etapa de potencia.

Diseño y desarrollo de Rosnnel Moncada. La [licencia de estudio individual](LICENSE) permite estudiar y modificar el material en privado. La docencia institucional que requiera autorización se ofrece mediante licencia de pago. El uso comercial se acuerda por separado.
