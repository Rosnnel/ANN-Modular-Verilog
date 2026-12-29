# Descripción modular de una red neuronal artificial en Verilog

Para implementar una red neuronal artificial en una FPGA se requiere establecer cómo se representarán los datos de entrada, los pesos y los valores de sesgo de cada una de las neuronas, así como la forma en que se realizarán las multiplicaciones y las sumas necesarias para obtener la salida de cada capa. Dado que los productos asociados a una neurona se pueden calcular de manera independiente, es posible implementar varios multiplicadores y realizar estas operaciones simultáneamente.

La red que se describe a continuación cuenta con cinco entradas, una capa oculta de diez neuronas con función de activación ReLU y una neurona de salida con función lineal. Por lo tanto, para la primera capa se requieren cincuenta productos y para la salida se requieren diez. Los resultados parciales se almacenan en registros, de manera que las sumas y la adecuación del formato numérico se realizan en ciclos sucesivos.

```mermaid
flowchart LR
    A["Referencia, muestra y realimentación"] --> I["5 registros de entrada"]
    I --> M["50 productos en paralelo"]
    M --> H["Sumas, sesgo y 10 ReLU"]
    H --> O["10 productos y suma lineal"]
    O --> R["Redondeo y límites"]
    R --> D["DataOut"]
```

## Conformación de los datos de entrada

En una aplicación en la cual se utiliza la diferencia entre una referencia y una variable medida, el valor actual del error no permite determinar por sí solo si la variable está aumentando o disminuyendo. Por esta razón, en la [capa de entrada](rtl/ANNInputLayer.v) se conservan el error actual, los dos errores anteriores y los dos últimos valores de la señal de realimentación.

Al iniciar un cálculo, el valor presente en `DutyFeedback` corresponde a la acción que ya se aplicó al sistema. El registro que conservaba este valor antes de la captura contiene entonces la acción aplicada en el periodo anterior. La actualización se realiza únicamente al aceptar una nueva muestra, de modo que los ciclos empleados en calcular la salida no desplazan nuevamente el historial.

## Operación de las neuronas

Para cada neurona de la [capa oculta](rtl/ANNHiddenLayer.v) se realiza la suma de los productos de las entradas por sus respectivos pesos y se adiciona el sesgo. Los datos se representan con 18 bits con signo, 12 de ellos fraccionarios. Como el producto conserva 24 bits fraccionarios, es necesario alinear el sesgo antes de sumarlo. Una vez realizada la suma se redondea el resultado y se aplica la limitación correspondiente a la función de activación.

En el [controlador](rtl/ANNController.v), el flanco en el que coinciden `StartANN` y `ANNReady` se toma como referencia para determinar la latencia.

| Flancos desde la aceptación | Módulos | Operación |
|---|---|---|
| 0 | [Capa de entrada](rtl/ANNInputLayer.v) y [registro](rtl/ANNInputNeuron.v) | Guarda tres muestras de error y dos de realimentación. |
| 1 a 4 | [Capa oculta](rtl/ANNHiddenLayer.v) y [neurona ReLU](rtl/ANNHiddenNeuronReLU.v) | Calcula productos simultáneos, alinea el sesgo y redondea al activar. |
| 5 a 9 | [Capa de salida](rtl/ANNOutputLayer.v) y [neurona lineal](rtl/ANNOutputNeuronLinear.v) | Reduce los diez productos en un árbol de sumas y cuantiza. |
| 10 | [Controlador](rtl/ANNController.v) | Actualiza la salida y vuelve al estado disponible. |

Durante estos diez ciclos el controlador ignora las solicitudes adicionales. La siguiente muestra puede aceptarse en el flanco 11. Esta diferencia entre latencia e intervalo de aceptación es importante cuando se desea determinar la frecuencia a la cual se puede actualizar la salida.

## Comprobación de la descripción

Para verificar el cálculo se aprovecha que la diferencia entre ReLU(x) y ReLU(−x) es igual a x. El [generador de coeficientes](sim/demo.py) utiliza dos neuronas por cada entrada y asigna pesos conocidos. Esto permite calcular la salida esperada mediante una expresión afín independiente del árbol de sumadores implementado en Verilog.

Con Python 3, Make e Icarus Verilog instalados, se debe ejecutar `make test` desde la raíz. El [banco de pruebas](sim/ANNController_TB.sv) aplica inicialmente los cuatro casos de la tabla en el orden indicado. Si se cambia la secuencia, también cambian los valores almacenados en la capa de entrada.

| Referencia | Muestra | Realimentación | Salida esperada en secuencia |
|---:|---:|---:|---:|
| 0 | 0 | 0 | 144 |
| 1023 | 0 | 624 | 593 |
| 0 | 1023 | 0 | 0 |
| 512 | 512 | 312 | 593 |

La simulación comprende 260 transacciones, incluyendo las condiciones de saturación y el reinicio durante una operación. El resultado esperado es `PASS ANN 260 cases | 10 cycles | reset and busy`. Con `make demo` se generan únicamente las memorias y los vectores de prueba en `build/demo/`.

Los coeficientes de este ejemplo se utilizan exclusivamente para comprobar la arquitectura de inferencia en simulación. El ejemplo no debe conectarse a una etapa de potencia.

Diseño y desarrollo de Rosnnel Moncada. La [licencia de estudio individual](LICENSE) permite estudiar y modificar el material en privado. La docencia institucional que requiera autorización se ofrece mediante licencia de pago. El uso comercial se acuerda por separado.
