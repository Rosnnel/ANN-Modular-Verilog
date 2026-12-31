# Descripción modular de una red neuronal artificial en Verilog

Al medir periódicamente una variable y comparar su valor con el que se desea obtener, es posible que en dos instantes diferentes se presente el mismo error. Por ejemplo, para una referencia de 100 y una medida de 95 se obtiene un error de cinco unidades. Si la medida anterior fue de 90, la variable se está aproximando a la referencia. Si fue de 98, se está alejando de ella. Por esta razón, al determinar la acción que se va a realizar sobre el sistema puede ser de interés conservar, además del error actual, información de los instantes anteriores.

Una forma de relacionar estos datos para obtener un valor de salida consiste en utilizar una **red neuronal artificial** (ANN, por sus siglas en inglés). La red está conformada por unidades de cálculo denominadas neuronas. En cada neurona se multiplica el valor de cada entrada por un coeficiente, denominado peso, se suman los productos y se adiciona un término independiente o sesgo. Al resultado de esta operación se le aplica una función de activación que determina la salida de la neurona.

Cuando varias neuronas reciben los mismos datos se pueden utilizar pesos diferentes en cada una de ellas. Sus salidas constituyen entonces un nuevo conjunto de datos que puede utilizar otra neurona para realizar el cálculo siguiente. De esta manera se organiza la red en capas.

Para estudiar la implementación de estas operaciones en un dispositivo de lógica programable (FPGA) se describió en Verilog una red de cinco entradas, diez neuronas en la capa intermedia u oculta y una neurona de salida. En la figura se muestra cómo se distribuyen las operaciones desde que se acepta una muestra hasta que se actualiza la salida de la red.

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

En el ejemplo inicial se utilizaron dos medidas consecutivas para establecer si la variable se aproximaba a la referencia. En la [capa de entrada](rtl/ANNInputLayer.v) se calcula el error restando la medida de la referencia y se conservan, además del valor actual, los dos errores anteriores. Las dos entradas restantes corresponden a los últimos valores de la señal de realimentación.

Al iniciar un cálculo, el valor presente en `DutyFeedback` corresponde a la acción que ya se aplicó al sistema. El registro que conservaba este valor antes de la captura contiene entonces la acción aplicada en el periodo anterior. La actualización se realiza únicamente al aceptar una nueva muestra, de modo que los ciclos empleados en calcular la salida no desplazan nuevamente el historial.

## Operación de las neuronas

Como cada neurona de la [capa oculta](rtl/ANNHiddenLayer.v) recibe cinco datos, para las diez neuronas se requieren cincuenta multiplicaciones. Los productos son independientes y se pueden calcular simultáneamente. Para efectuar las sumas, en cambio, se debe disponer de los resultados de las multiplicaciones. Por esta razón se almacenan los resultados parciales en registros y se distribuye el cálculo en varios ciclos de reloj.

Los datos se representan en punto fijo con 18 bits con signo, de los cuales 12 corresponden a la parte fraccionaria. Al multiplicar dos datos se obtienen 24 bits fraccionarios. Para adicionar el sesgo a la suma de los productos se requiere entonces hacer coincidir la posición del punto binario en ambos términos.

Una vez se ha redondeado el resultado se aplica la función de activación de la capa oculta, denominada unidad lineal rectificada (ReLU). Con esta función los valores negativos se hacen cero y los positivos se conservan dentro del intervalo de representación. Las diez salidas obtenidas se multiplican por los pesos de la neurona de salida. En esta última se utiliza una función lineal y el dato se adecúa al intervalo de salida del circuito.

Para determinar la latencia, es decir, el tiempo que transcurre entre la aceptación de una muestra y la actualización de la salida, se toma como origen el flanco en el cual el [controlador](rtl/ANNController.v) recibe la solicitud `StartANN` mientras se encuentra disponible, condición indicada por `ANNReady`.

| Flancos desde la aceptación | Módulos | Operación |
|---|---|---|
| 0 | [Capa de entrada](rtl/ANNInputLayer.v) y [registro](rtl/ANNInputNeuron.v) | Guarda tres muestras de error y dos de realimentación. |
| 1 a 4 | [Capa oculta](rtl/ANNHiddenLayer.v) y [neurona ReLU](rtl/ANNHiddenNeuronReLU.v) | Calcula productos simultáneos, alinea el sesgo y redondea al activar. |
| 5 a 9 | [Capa de salida](rtl/ANNOutputLayer.v) y [neurona lineal](rtl/ANNOutputNeuronLinear.v) | Reduce los diez productos en un árbol de sumas y cuantiza. |
| 10 | [Controlador](rtl/ANNController.v) | Actualiza la salida y vuelve al estado disponible. |

Durante estos diez ciclos el controlador ignora las solicitudes adicionales. La siguiente muestra puede aceptarse en el flanco 11. Esta diferencia entre latencia e intervalo de aceptación es importante cuando se desea determinar la frecuencia a la cual se puede actualizar la salida.

## Comprobación de la descripción

Para verificar el cálculo se aprovecha que la diferencia entre ReLU(x) y ReLU(−x) es igual a x. El [generador de coeficientes](sim/demo.py) utiliza dos neuronas por cada entrada y asigna pesos conocidos. Por ejemplo, si el valor aplicado a la pareja es −3, la primera neurona entrega cero y la segunda entrega 3. Al restar las dos salidas se recupera el valor −3. Con esta relación se calcula la salida esperada mediante una expresión afín independiente del árbol de sumadores implementado en Verilog.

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
