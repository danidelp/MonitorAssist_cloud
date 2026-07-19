#!/bin/bash

echo "========================================================="
echo "Inicializando entorno AWS en LocalStack para MonitorAssist"
echo "========================================================="

# Comando alias proporcionado por LocalStack para llamar a AWS CLI configurado localmente
# LocalStack ejecuta scripts en ready.d cuando el servicio ya está listo para recibir peticiones

echo "1. Creando tabla DynamoDB: MonitorAssist_Config..."
awslocal dynamodb create-table \
    --table-name MonitorAssist_Config \
    --attribute-definitions \
        AttributeName=config_type,AttributeType=S \
    --key-schema \
        AttributeName=config_type,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST \
    --region us-east-1

echo "2. Creando tabla DynamoDB: MonitorAssist_Messages..."
awslocal dynamodb create-table \
    --table-name MonitorAssist_Messages \
    --attribute-definitions \
        AttributeName=node_id,AttributeType=S \
        AttributeName=packet_id,AttributeType=N \
    --key-schema \
        AttributeName=node_id,KeyType=HASH \
        AttributeName=packet_id,KeyType=RANGE \
    --billing-mode PAY_PER_REQUEST \
    --region us-east-1

echo "========================================================="
echo "Inicialización completada. Tablas creadas:"
awslocal dynamodb list-tables --region us-east-1
echo "========================================================="
