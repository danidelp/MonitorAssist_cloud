# Arquitectura Cloud (AWS) para MonitorAssist

Este documento recoge las decisiones de diseño arquitectónico para el despliegue del proyecto MonitorAssist en la nube de Amazon Web Services (AWS), así como su emulación local mediante LocalStack.

## 1. Visión General

La arquitectura está diseñada para ingerir eficientemente la telemetría y eventos procedentes de una red mesh (Meshtastic), procesarlos de forma centralizada y visualizarlos en tiempo real. Combina servicios nativos "serverless" de AWS con servidores EC2 clásicos para mantener un equilibrio entre escalabilidad y coste.

---

## 2. Ingesta de Datos (MQTT y Gateway)
*   **Servicio AWS:** AWS IoT Core.
*   **Comportamiento del Gateway:** Para evitar la pérdida de datos del puerto personalizado (`PRIVATE_APP`), el gateway físico de Meshtastic tiene desactivada la conversión a JSON (`mqtt.json_enabled false`). Actúa como un puente pasivo, enviando el paquete binario de Protobuf crudo (`ServiceEnvelope`) directamente al topic MQTT designado.

---

## 3. Procesamiento y Decodificación (Patrón ETL en Node-RED)
Debido a la naturaleza binaria, cifrada y personalizada del payload, se descarta el uso de *AWS IoT Rules* para la inserción directa en base de datos. En su lugar, se delega toda la inteligencia de decodificación a un motor **ETL (Extract, Transform, Load)** centralizado en una instancia EC2.

*   **Motor:** Node-RED.
*   **Flujo de transformación (Decodificación en 2 capas):**
    1.  **Extract:** Node-RED se suscribe a AWS IoT Core y recibe el buffer binario original.
    2.  **Unwrap Capa 1 (Meshtastic):** Utiliza los archivos `.proto` oficiales de Meshtastic para decodificar el `ServiceEnvelope` externo.
    3.  **Descifrado Criptográfico:** Extrae el campo `packet.encrypted` y aplica AES-CTR usando las claves almacenadas en base de datos y los metadatos del paquete (Nonce) para obtener el payload en claro.
    4.  **Unwrap Capa 2 (MonitorAssist):** Utiliza el archivo `.proto` personalizado del proyecto para decodificar el payload descifrado y obtener un JSON con las variables finales (latitud, longitud, ritmo cardíaco).
    5.  **Load:** Node-RED inserta el JSON final, ya limpio y estructurado, en DynamoDB.

---

## 4. Almacenamiento (Base de Datos NoSQL)
Se utiliza **Amazon DynamoDB (NoSQL)** debido a su alta velocidad de escritura y flexibilidad de esquema.

El modelo de datos se compone de dos tablas:

### 4.1. Tabla de Configuración (`MonitorAssist_Config`)
Almacena el estado estático y las reglas del servidor.
*   **Partition Key:** `config_type` (String)
*   **Datos:** Claves de descifrado (PSK), configuración de Telegram, zonas de *Geofencing*. Node-RED consulta esta tabla dinámicamente para procesar las alertas.

### 4.2. Tabla de Telemetría y Mensajes (`MonitorAssist_Messages`)
Almacena el flujo histórico de alertas y métricas.
*   **Partition Key:** `node_id` (String)
*   **Sort Key:** `packet_id` (Number)
*   **Deduplicación Automática:** Dado que Node-RED extrae el `packet_id` del `ServiceEnvelope` en el primer paso de decodificación, utiliza este ID único como *Sort Key* al insertar en DynamoDB. Si por efecto del *flooding* de la red mesh llega un mensaje duplicado, DynamoDB lo detectará como una actualización del mismo registro, deduplicando los datos nativamente.
