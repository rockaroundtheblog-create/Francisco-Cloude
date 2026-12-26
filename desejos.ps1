# Pagina privada "Discogs Wants": os discos da wantlist do Discogs que estao a venda.
# A API do Discogs nao da os anuncios um a um nem a data deles; da, por disco, quantos ha a venda e o
# preco mais baixo. Por isso compara-se com a execucao anterior: quando um disco passa a ter MAIS
# anuncios do que tinha, guarda-se essa data ("desde") e ele sobe para o topo da pagina.
# Tudo (incluindo o estado para comparar) vai encriptado dentro de desejos.html com PROCURO_SENHA,
# como em procuro.ps1. O registo da execucao e publico: nunca escrever la nomes de discos.
# Datas exatas ("Listed"): datas-listed.json traz as datas dos anuncios tiradas de uma pagina "Items I Want"
# guardada no browser (importar-datas.ps1), encriptadas com o DISCOGS_TOKEN (que tambem existe no GitHub).
# Uso: .\desejos.ps1 [-Saida desejos.html] [-Max 100] [-SoDatas]
#   -Max: so os primeiros, para testar;  -SoDatas: junta as datas a pagina que ja existe, sem perguntar ao Discogs
param([string]$Saida, [int]$Max = 0, [switch]$SoDatas)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$dir = $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Ler-Texto($p) { [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8) }

$chaves = @{}
$envPath = Join-Path $dir 'chaves.env'
if (Test-Path $envPath) { foreach ($l in Get-Content $envPath) { if ($l -match '^\s*([A-Z_]+)\s*=\s*(.*?)\s*$') { $chaves[$Matches[1]] = $Matches[2] } } }
foreach ($n in 'DISCOGS_TOKEN', 'PROCURO_SENHA') {
    if (-not $chaves[$n] -and (Test-Path "env:$n")) { $chaves[$n] = (Get-Item "env:$n").Value }
    if (-not $chaves[$n]) { throw "Falta $n." }
}
$cab = @{ 'User-Agent' = 'Leiloes45/1.0'; Authorization = "Discogs token=$($chaves['DISCOGS_TOKEN'])" }

function Pedir-Json($url) {
    for ($tentativa = 1; ; $tentativa++) {
        try { $r = Invoke-WebRequest -Uri $url -Headers $cab -UseBasicParsing -TimeoutSec 60; break }
        catch {
            $codigo = 0; try { $codigo = [int]$_.Exception.Response.StatusCode } catch {}
            # 404/403 nao mudam se se repetir; o resto (429, falhas de rede, 5xx) tenta-se mais 2 vezes
            if ($codigo -in 403, 404 -or $tentativa -ge 3) { throw }
            Start-Sleep -Seconds (20 * $tentativa)
        }
    }
    [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) | ConvertFrom-Json
}

# --- encriptar / desencriptar (igual a procuro.ps1): PBKDF2-SHA256 -> 32 bytes AES + 32 bytes HMAC ---
function Chaves-Senha($senha, [byte[]]$sal, [int]$voltas) {
    $kdf = New-Object Security.Cryptography.Rfc2898DeriveBytes($senha, $sal, $voltas, [Security.Cryptography.HashAlgorithmName]::SHA256)
    $k = $kdf.GetBytes(64)
    @{ aes = [byte[]]$k[0..31]; mac = [byte[]]$k[32..63] }
}
function Encriptar($texto, $senha) {
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    $sal = New-Object byte[] 16; $rng.GetBytes($sal)
    $iv = New-Object byte[] 16; $rng.GetBytes($iv)
    $voltas = 200000
    $k = Chaves-Senha $senha $sal $voltas
    $aes = [Security.Cryptography.Aes]::Create(); $aes.Mode = 'CBC'; $aes.Padding = 'PKCS7'; $aes.Key = $k.aes; $aes.IV = $iv
    $claro = $utf8.GetBytes($texto)
    $cifra = $aes.CreateEncryptor().TransformFinalBlock($claro, 0, $claro.Length)
    $mac = (New-Object Security.Cryptography.HMACSHA256 (, $k.mac)).ComputeHash([byte[]]($iv + $cifra))
    [ordered]@{ v = 1; voltas = $voltas; sal = [Convert]::ToBase64String($sal); iv = [Convert]::ToBase64String($iv)
                mac = [Convert]::ToBase64String($mac); dados = [Convert]::ToBase64String($cifra) }
}
function Desencriptar($p, $senha) {
    $sal = [Convert]::FromBase64String($p.sal); $iv = [Convert]::FromBase64String($p.iv); $cifra = [Convert]::FromBase64String($p.dados)
    $k = Chaves-Senha $senha $sal ([int]$p.voltas)
    $mac = (New-Object Security.Cryptography.HMACSHA256 (, $k.mac)).ComputeHash([byte[]]($iv + $cifra))
    if ([Convert]::ToBase64String($mac) -ne $p.mac) { return $null }   # palavra-passe diferente
    $aes = [Security.Cryptography.Aes]::Create(); $aes.Mode = 'CBC'; $aes.Padding = 'PKCS7'; $aes.Key = $k.aes; $aes.IV = $iv
    $utf8.GetString($aes.CreateDecryptor().TransformFinalBlock($cifra, 0, $cifra.Length))
}

# data em que se viu um anuncio novo: agora, se ha mais a venda do que da ultima vez; senao a que ja tinha.
# Disco visto pela primeira vez: sem data (nao se sabe ha quanto tempo esta a venda).
function Data-Nova($antes, [int]$n, $agora) {
    if ($null -eq $antes) { return $null }
    if ($n -gt [int]$antes.n) { return $agora }
    return $antes.d
}

# o anuncio importado mais recente, se for ele o que se viu em $d; $null se $d for de outro anuncio, de que nao se sabe o numero.
# $d e a hora em que se deu pelo anuncio, sempre depois da hora em que foi posto a venda.
function Anuncio-Certo($d, $todos, $agora, $anterior) {
    $x = @($todos | Where-Object { $_ }) | Select-Object -First 1
    if (-not $x) { return $null }
    if (-not $d -or [string]::CompareOrdinal([string]$d, $x.d) -le 0) { return $x }
    # visto agora mesmo, e o importado foi posto a venda depois da execucao anterior: e esse
    if ($d -eq $agora) { if ($anterior -and [string]::CompareOrdinal($x.d, [string]$anterior) -gt 0) { return $x }; return $null }
    # a pagina do Discogs foi guardada depois de se dar por ele, e mostra um anuncio dessa altura (ate 2 dias antes)
    if ($x.s -and [string]::CompareOrdinal([string]$d, $x.s) -le 0 -and ([DateTimeOffset]::Parse($d) - [DateTimeOffset]::Parse($x.d)).TotalHours -le 48) { return $x }
    return $null
}

$ficheiro = Join-Path $dir 'desejos.html'
if ($Saida) { $ficheiro = if ([IO.Path]::IsPathRooted($Saida)) { $Saida } else { Join-Path $dir $Saida } }

# --- 1) o que se viu na execucao anterior ---
$antes = @{}; $inicio = $null; $velho = $null
if (Test-Path $ficheiro) {
    $h = Ler-Texto $ficheiro
    $a = $h.IndexOf('const C={')
    if ($a -ge 0) {
        $pac = $h.Substring($a + 8, $h.IndexOf(';', $a) - $a - 8) | ConvertFrom-Json
        $txt = Desencriptar $pac $chaves['PROCURO_SENHA']
        if ($txt) {
            $velho = $txt | ConvertFrom-Json; $inicio = $velho.inicio
            foreach ($q in $velho.estado.PSObject.Properties) { $antes[$q.Name] = $q.Value }
        } else { Write-Warning 'A palavra-passe mudou: as comparacoes recomecam do zero.' }
    }
}
$agora = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
# anuncios importados: numero do disco -> anuncios { d = data, num, p = pais de envio, s = quando se guardou a pagina, v = preco na moeda c, e = em euros, m = estado do disco, k = da capa }, o mais recente primeiro
$listed = @{}
$datasPath = Join-Path $dir 'datas-listed.json'
if (Test-Path $datasPath) {
    $txtD = Desencriptar (Ler-Texto $datasPath | ConvertFrom-Json) $chaves['DISCOGS_TOKEN']
    if ($txtD) { foreach ($q in ($txtD | ConvertFrom-Json).PSObject.Properties) { $listed[$q.Name] = @($q.Value | Where-Object { $_.num }) } }
    else { Write-Warning 'datas-listed.json foi feito com outro DISCOGS_TOKEN: ignorado.' }
}
function Gravar-Pagina($dados) {
    $pacote = Encriptar ($dados | ConvertTo-Json -Depth 6 -Compress) $chaves['PROCURO_SENHA']
    $modelo = Ler-Texto (Join-Path $dir 'modelo-desejos.html')
    $logo = Join-Path $dir 'player.gif'
    if (Test-Path $logo) { $modelo = $modelo.Replace('src="player.gif"', 'src="data:image/gif;base64,' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($logo)) + '"') }
    [IO.File]::WriteAllText($ficheiro, $modelo.Replace('/*CIFRA*/null', ($pacote | ConvertTo-Json -Compress)), $utf8)
}
if ($SoDatas) {
    if (-not $velho) { throw 'Nao ha pagina anterior que se consiga abrir para juntar as datas.' }
    $com = 0
    foreach ($i in $velho.itens) {
        $todos = @($listed[[string]$i.id] | Where-Object { $_ }); $an = Anuncio-Certo $i.desde $todos
        if ($an) { $i.desde = $an.d }; if ($i.desde) { $com++ }
        $i | Add-Member -NotePropertyMembers @{ anuncio = $an; anuncios = $todos } -Force
        $velho.estado.([string]$i.id).d = $i.desde
    }
    Gravar-Pagina $velho
    Write-Host "Datas importadas: $($listed.Count); discos a venda com data: $com de $(@($velho.itens).Count)"
    exit 0
}
if (-not $inicio) { $inicio = $agora }

# --- 2) a wantlist ---
$conta = (Pedir-Json 'https://api.discogs.com/oauth/identity').username
$quero = @(); $pag = 1
do {
    $r = Pedir-Json "https://api.discogs.com/users/$conta/wants?per_page=100&page=$pag&sort=added&sort_order=desc"
    $quero += @($r.wants); $totalPag = [int]$r.pagination.pages; $pag++
    Start-Sleep -Milliseconds 1100
} while ($pag -le $totalPag -and -not ($Max -and $quero.Count -ge $Max))
if ($Max) { $quero = @($quero | Select-Object -First $Max) }
Write-Host "Wantlist: $($quero.Count) discos; estado anterior: $($antes.Count)"

# --- 3) quantos ha a venda de cada um (cerca de 1 pedido por segundo: limite do Discogs) ---
$estado = [ordered]@{}; $itens = @(); $falhas = 0; $novos = 0; $relogio = [Diagnostics.Stopwatch]::StartNew()
foreach ($w in $quero) {
    # um pedido a cada 1,05 s, contando o tempo da resposta do anterior
    $espera = 1050 - $relogio.ElapsedMilliseconds; if ($espera -gt 0) { Start-Sleep -Milliseconds $espera }; $relogio.Restart()
    $id = [string]$w.id; $b = $w.basic_information
    try { $s = Pedir-Json "https://api.discogs.com/marketplace/stats/$($id)?curr_abbr=EUR" }
    catch {
        # sem resposta: mantem o que se sabia, para a proxima comparacao continuar certa
        $falhas++; if ($antes.ContainsKey($id)) { $estado[$id] = $antes[$id] }
        continue
    }
    $n = 0; if ($s.num_for_sale) { $n = [int]$s.num_for_sale }
    $d = Data-Nova $antes[$id] $n $agora
    if ($d -eq $agora) { $novos++ }
    # anuncios importados deste disco que ainda estao a venda (os vendidos ficam de fora), com o pais de envio
    $todos = @(); $an = $null
    if ($n -gt 0) {
        foreach ($x in @($listed[$id] | Where-Object { $_ })) {
            Start-Sleep -Milliseconds ([Math]::Max(0, 1050 - $relogio.ElapsedMilliseconds)); $relogio.Restart()
            try { $l = Pedir-Json "https://api.discogs.com/marketplace/listings/$($x.num)?curr_abbr=EUR" } catch { continue }
            if ($l.status -ne 'For Sale') { continue }
            if ($l.ships_from) { $x.p = [string]$l.ships_from }
            $x | Add-Member -NotePropertyMembers @{ m = [string]$l.condition; k = [string]$l.sleeve_condition } -Force
            if ($l.original_price) { $x | Add-Member -NotePropertyMembers @{ c = [string]$l.original_price.curr_abbr; v = $l.original_price.value; e = $l.price.value } -Force }
            $todos += $x
        }
        # o cartao abre o mais recente, a nao ser que se tenha visto depois outro anuncio (de que nao se sabe o numero)
        $an = Anuncio-Certo $d $todos $agora $velho.gerado; if ($an) { $d = $an.d }
    }
    $estado[$id] = [ordered]@{ n = $n; d = $d }
    if ($n -gt 0) {
        $artista = (@($b.artists | ForEach-Object { $_.name -replace '\s*\(\d+\)$', '' }) -join ' / ')
        $lab = @($b.labels)[0]
        $itens += [ordered]@{
            id = $id; artista = $artista; titulo = [string]$b.title
            editora = $(if ($lab) { [string]$lab.name -replace '\s*\(\d+\)$', '' } else { '' }); cat = $(if ($lab) { [string]$lab.catno } else { '' })
            ano = $(if ([int]$b.year -gt 0) { [int]$b.year } else { $null })
            formato = (@($b.formats | ForEach-Object { @($_.descriptions) + $_.text } | Where-Object { $_ } | Select-Object -Unique) -join ', ')
            styles = @($(if (@($b.styles).Count) { $b.styles } else { $b.genres }) | Where-Object { $_ })
            img = [string]$b.cover_image; n = $n
            preco = $(if ($s.lowest_price) { [double]$s.lowest_price.value } else { $null }); moeda = $(if ($s.lowest_price) { [string]$s.lowest_price.currency } else { 'EUR' })
            desde = $d; anuncio = $an; anuncios = @($todos); juntei = [string]$w.date_added
        }
    }
}
if ($falhas -gt $quero.Count / 5) { throw "O Discogs falhou em $falhas de $($quero.Count) discos: fica a pagina anterior." }
Write-Host "A venda: $($itens.Count); com anuncios novos desde a ultima vez: $novos; sem resposta: $falhas"

# --- 4) pagina encriptada ---
$dados = [ordered]@{ gerado = $agora; inicio = $inicio; total = $quero.Count; itens = $itens; estado = $estado }
Gravar-Pagina $dados
Write-Host 'Pagina Discogs Wants gerada (encriptada).'
