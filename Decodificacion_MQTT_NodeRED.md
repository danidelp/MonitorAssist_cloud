# Estrategia de Decodificación MQTT en Node-RED

Este documento recoge las conclusiones arquitectónicas sobre cómo manejar el tráfico MQTT de los gateways físicos hacia la nube, las limitaciones de los formatos nativos de Meshtastic y la estrategia de decodificación en Node-RED para el proyecto MonitorAssist.

## 1. El Problema del Formato JSON Nativo de Meshtastic

Meshtastic permite activar el envío de paquetes en formato JSON hacia el broker MQTT mediante el comando `meshtastic --set mqtt.json_enabled true`. Esto facilita la lectura humana y la integración directa de los datos.

Sin embargo, **presenta una limitación crítica para MonitorAssist:**
*   El conversor interno de Meshtastic solo está programado para serializar a JSON un número cerrado de aplicaciones oficiales (como `TEXT_MESSAGE_APP`, `TELEMETRY_APP`, `NODEINFO_APP`, etc.).
*   El firmware de la pulsera emisora de MonitorAssist (`MonitorAssistModule.cpp`) empaqueta sus datos usando el puerto personalizado **`meshtastic_PortNum_PRIVATE_APP`**.
*   **Consecuencia:** Cuando el Gateway recibe el paquete `PRIVATE_APP` y trata de convertirlo a JSON, el serializador lo ignora por ser desconocido. El resultado es un mensaje JSON vacío, sin el campo `payload` y con el campo `type: ""`, perdiéndose por completo la telemetría (latitud, longitud, pulsaciones).

## 2. La Solución: Enrutamiento en Protobuf Binario

Dado que el gateway no puede traducir `PRIVATE_APP` a JSON de forma nativa, se ha concluido que el Gateway debe actuar como un "puente transparente" en la red, sin procesar la carga.

*   **Configuración del Gateway:** Se debe mantener desactivado el JSON nativo: 
    `meshtastic --set mqtt.json_enabled false`
*   **Comportamiento:** El Gateway reenviará el paquete binario crudo y comprimido (un `ServiceEnvelope` de Protobuf) directamente al topic MQTT designado para datos encriptados (`msh/REGION/2/e/CHANNELNAME/USERID`).
*   **Ventaja:** Al no intentar serializarlo a JSON en el origen, el payload con la telemetría personalizada se conserva de forma totalmente íntegra.

## 3. Flujo de Decodificación en Node-RED (Fase 1)

El "Cerebro" de la arquitectura en Node-RED asumirá toda la responsabilidad de la deserialización y desencriptado, siguiendo este flujo:

1.  **Ingesta MQTT:** Node-RED se suscribe al topic binario (terminado en `/e/`) y recibe los mensajes como datos crudos (`Buffer`).
2.  **Deserialización de la Envoltura (ServiceEnvelope):** 
    *   Se utiliza el nodo `node-red-contrib-protobuf` cargando el archivo oficial `mqtt.proto` de Meshtastic.
    *   Este nodo procesará el Buffer y devolverá un objeto JSON estructurado perfecto y fiable.
3.  **Extracción del Payload Encriptado:**
    *   Dentro de ese JSON resultante, existirá un campo llamado `packet.encrypted` que contendrá los bytes encriptados del mensaje interno.
4.  **Descifrado Criptográfico (AES-CTR):**
    *   Se aplicará la clave criptográfica del canal (por defecto `AQ==` en AES-128 para canales públicos como LongFast, o la PSK elegida en el `AssistChann`) sobre el campo `packet.encrypted`.
5.  **Extracción Final de Telemetría:**
    *   El resultado descifrado será otro Buffer binario, el cual se pasará nuevamente por un nodo Protobuf, pero esta vez utilizando el esquema personalizado del proyecto (`monitor_assist.proto`).
    *   A la salida de este último nodo se obtendrán las variables listas para ingestar en AWS DynamoDB o visualizar en Dashboard: `lat`, `lon` y `heart_rate`.
