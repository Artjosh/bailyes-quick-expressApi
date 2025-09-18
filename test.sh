#!/bin/bash

# Script para enviar 40 mensagens diferentes simultaneamente
numero="555186447031"
uri="http://localhost:3000/send"

# Array com 40 mensagens numeradas
mensagens=(
    "Mensagem de teste número 01"
    "Mensagem de teste número 02"
    "Mensagem de teste número 03"
    "Mensagem de teste número 04"
    "Mensagem de teste número 05"
    "Mensagem de teste número 06"
    "Mensagem de teste número 07"
    "Mensagem de teste número 08"
    "Mensagem de teste número 09"
    "Mensagem de teste número 10"
    "Mensagem de teste número 11"
    "Mensagem de teste número 12"
    "Mensagem de teste número 13"
    "Mensagem de teste número 14"
    "Mensagem de teste número 15"
    "Mensagem de teste número 16"
    "Mensagem de teste número 17"
    "Mensagem de teste número 18"
    "Mensagem de teste número 19"
    "Mensagem de teste número 20"
    "Mensagem de teste número 21"
    "Mensagem de teste número 22"
    "Mensagem de teste número 23"
    "Mensagem de teste número 24"
    "Mensagem de teste número 25"
    "Mensagem de teste número 26"
    "Mensagem de teste número 27"
    "Mensagem de teste número 28"
    "Mensagem de teste número 29"
    "Mensagem de teste número 30"
    "Mensagem de teste número 31"
    "Mensagem de teste número 32"
    "Mensagem de teste número 33"
    "Mensagem de teste número 34"
    "Mensagem de teste número 35"
    "Mensagem de teste número 36"
    "Mensagem de teste número 37"
    "Mensagem de teste número 38"
    "Mensagem de teste número 39"
    "Mensagem de teste número 40"
)

# Cores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
WHITE='\033[1;37m'
NC='\033[0m' # No Color

echo -e "${GREEN}Iniciando envio de 40 mensagens simultâneas...${NC}"
echo -e "${YELLOW}Número destino: $numero${NC}"
echo -e "${YELLOW}Endpoint: $uri${NC}"
echo ""

# Função para enviar uma mensagem
send_message() {
    local index=$1
    local nome="Teste$((index + 1))"
    local mensagem="${mensagens[$index]}"
    
    local json_body=$(cat <<EOF
{
    "numero": "$numero",
    "nome": "$nome",
    "mensagem": "$mensagem"
}
EOF
)
    
    local response=$(curl -s -X POST "$uri" \
        -H "Content-Type: application/json" \
        -d "$json_body" \
        -w "HTTPSTATUS:%{http_code}")
    
    local http_code=$(echo "$response" | grep -o "HTTPSTATUS:[0-9]*" | cut -d: -f2)
    local body=$(echo "$response" | sed -E 's/HTTPSTATUS:[0-9]*$//')
    
    if [ "$http_code" -eq 200 ]; then
        echo "SUCCESS:$((index + 1)):$body"
    else
        echo "ERROR:$((index + 1)):HTTP $http_code - $body"
    fi
}

# Criar jobs em background para todas as mensagens
pids=()
for i in {0..39}; do
    send_message $i &
    pids+=($!)
    echo -e "${CYAN}Job $((i + 1)) iniciado${NC}"
done

echo ""
echo -e "${YELLOW}Aguardando conclusão de todos os jobs...${NC}"

# Aguardar todos os jobs terminarem e coletar resultados
sucessos=0
falhas=0
errors=()

for pid in "${pids[@]}"; do
    wait $pid
    result=$(jobs -p | grep -q $pid || echo "done")
done

# Capturar resultados dos jobs
exec 3< <(
    for i in {0..39}; do
        send_message $i
    done
)

# Processar resultados
while IFS= read -r line <&3; do
    if [[ $line == SUCCESS:* ]]; then
        ((sucessos++))
    elif [[ $line == ERROR:* ]]; then
        ((falhas++))
        error_msg=$(echo "$line" | cut -d: -f3-)
        errors+=("$error_msg")
    fi
done

exec 3<&-

# Método alternativo mais simples - executar jobs em paralelo
sucessos=0
falhas=0
temp_dir=$(mktemp -d)

# Executar todos os jobs em paralelo
for i in {0..39}; do
    (
        nome="Teste$((i + 1))"
        mensagem="${mensagens[$i]}"
        
        json_body=$(cat <<EOF
{
    "numero": "$numero",
    "nome": "$nome",
    "mensagem": "$mensagem"
}
EOF
)
        
        response=$(curl -s -X POST "$uri" \
            -H "Content-Type: application/json" \
            -d "$json_body" \
            -w "HTTPSTATUS:%{http_code}")
        
        http_code=$(echo "$response" | grep -o "HTTPSTATUS:[0-9]*" | cut -d: -f2)
        
        if [ "$http_code" -eq 200 ]; then
            echo "SUCCESS" > "$temp_dir/result_$i"
        else
            echo "ERROR:HTTP $http_code" > "$temp_dir/result_$i"
        fi
    ) &
done

# Aguardar todos os jobs
wait

# Contar resultados
sucessos=0
falhas=0
for i in {0..39}; do
    if [ -f "$temp_dir/result_$i" ]; then
        result=$(cat "$temp_dir/result_$i")
        if [[ $result == "SUCCESS" ]]; then
            ((sucessos++))
        else
            ((falhas++))
        fi
    fi
done

# Limpar arquivos temporários
rm -rf "$temp_dir"

# Exibir estatísticas
echo ""
echo -e "${GREEN}=== RESULTADOS ===${NC}"
echo -e "${WHITE}Total de mensagens: 40${NC}"
echo -e "${GREEN}Sucessos: $sucessos${NC}"
echo -e "${RED}Falhas: $falhas${NC}"
echo ""

if [ $falhas -gt 0 ]; then
    echo -e "${RED}Erros encontrados:${NC}"
    for error in "${errors[@]}"; do
        echo -e "${RED}- $error${NC}"
    done
    echo ""
fi

# Verificar status da fila após envios
echo -e "${YELLOW}Verificando status da fila...${NC}"
queue_response=$(curl -s -X GET "http://localhost:3000/queue/status")

if [ $? -eq 0 ]; then
    echo ""
    echo -e "${GREEN}=== STATUS DA FILA ===${NC}"
    
    # Extrair valores usando jq se disponível, senão usar grep/sed
    if command -v jq &> /dev/null; then
        waiting=$(echo "$queue_response" | jq -r '.queue.waiting')
        active=$(echo "$queue_response" | jq -r '.queue.active')
        completed=$(echo "$queue_response" | jq -r '.queue.completed')
        failed=$(echo "$queue_response" | jq -r '.queue.failed')
    else
        # Fallback sem jq
        waiting=$(echo "$queue_response" | grep -o '"waiting":[0-9]*' | cut -d: -f2)
        active=$(echo "$queue_response" | grep -o '"active":[0-9]*' | cut -d: -f2)
        completed=$(echo "$queue_response" | grep -o '"completed":[0-9]*' | cut -d: -f2)
        failed=$(echo "$queue_response" | grep -o '"failed":[0-9]*' | cut -d: -f2)
    fi
    
    echo -e "${YELLOW}Aguardando: $waiting${NC}"
    echo -e "${CYAN}Ativas: $active${NC}"
    echo -e "${GREEN}Concluídas: $completed${NC}"
    echo -e "${RED}Falhadas: $failed${NC}"
else
    echo -e "${RED}Erro ao verificar status da fila${NC}"
fi

echo ""
echo -e "${GREEN}Teste concluído! Verifique o dashboard em: http://localhost:3000/admin/queues${NC}"
