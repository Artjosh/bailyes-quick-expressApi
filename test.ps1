# Configuração
$numero = "5513991908786"
$uri = "http://localhost:3000/send"
$queueUri = "http://localhost:3000/queue/status"

# Cores para output
$Green = "Green"
$Yellow = "Yellow"
$Red = "Red"
$Cyan = "Cyan"
$White = "White"

Write-Host "Iniciando envio de 40 mensagens simultâneas..." -ForegroundColor $Green
Write-Host "Número destino: $numero" -ForegroundColor $Yellow
Write-Host "Endpoint: $uri" -ForegroundColor $Yellow
Write-Host ""

# Lista de Jobs
$jobs = @()

# Loop para iniciar 40 requisições
0..39 | ForEach-Object {
    $index = $_
    $msgNum = "{0:D2}" -f ($index + 1)
    $nome = "Teste$($index + 1)"
    $mensagem = "Mensagem de teste número $msgNum"

    # JSON Body
    $body = @{
        numero = $numero
        nome = $nome
        mensagem = $mensagem
    } | ConvertTo-Json

    # Iniciar Job em background
    $job = Start-Job -ScriptBlock {
        param($uri, $body, $index)
        try {
            $response = Invoke-RestMethod -Uri $uri -Method Post -Body $body -ContentType "application/json" -ErrorAction Stop
            return @{ Status = "SUCCESS"; Index = $index; Msg = $response }
        }
        catch {
            return @{ Status = "ERROR"; Index = $index; Msg = $_.Exception.Message }
        }
    } -ArgumentList $uri, $body, $index

    $jobs += $job
    Write-Host "Job $($index + 1) iniciado" -ForegroundColor $Cyan
}

Write-Host ""
Write-Host "Aguardando conclusão de todos os jobs..." -ForegroundColor $Yellow

# Aguardar todos os jobs
$results = $jobs | Wait-Job | Receive-Job

# Processar resultados
$sucessos = 0
$falhas = 0
$errors = @()

foreach ($res in $results) {
    if ($res.Status -eq "SUCCESS") {
        $sucessos++
    }
    else {
        $falhas++
        $errors += "Erro no Job $($res.Index + 1): $($res.Msg)"
    }
}

# Remover jobs da memória
$jobs | Remove-Job

# Exibir Estatísticas
Write-Host ""
Write-Host "=== RESULTADOS ===" -ForegroundColor $Green
Write-Host "Total de mensagens: 40" -ForegroundColor $White
Write-Host "Sucessos: $sucessos" -ForegroundColor $Green
Write-Host "Falhas: $falhas" -ForegroundColor $Red
Write-Host ""

if ($falhas -gt 0) {
    Write-Host "Erros encontrados:" -ForegroundColor $Red
    $errors | ForEach-Object { Write-Host "- $_" -ForegroundColor $Red }
    Write-Host ""
}

# Verificar status da fila
Write-Host "Verificando status da fila..." -ForegroundColor $Yellow

try {
    $queueStatus = Invoke-RestMethod -Uri $queueUri -Method Get -ErrorAction Stop
    
    Write-Host ""
    Write-Host "=== STATUS DA FILA ===" -ForegroundColor $Green
    
    if ($queueStatus.queue) {
        Write-Host "Aguardando: $($queueStatus.queue.waiting)" -ForegroundColor $Yellow
        Write-Host "Ativas: $($queueStatus.queue.active)" -ForegroundColor $Cyan
        Write-Host "Concluídas: $($queueStatus.queue.completed)" -ForegroundColor $Green
        Write-Host "Falhadas: $($queueStatus.queue.failed)" -ForegroundColor $Red
    }
    else {
        Write-Host "Estrutura de resposta da fila inesperada." -ForegroundColor $Red
        Write-Host ($queueStatus | Out-String)
    }
}
catch {
    Write-Host "Erro ao verificar status da fila: $($_.Exception.Message)" -ForegroundColor $Red
}

Write-Host ""
Write-Host "Teste concluído! Verifique o dashboard em: http://localhost:3000/admin/queues" -ForegroundColor $Green
