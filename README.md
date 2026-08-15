# creator-video-pano

Pipeline de finalização (color grading + tratamento de áudio) para curtas-metragens,
pensado para levar material bruto ao padrão profissional de exibição em
**1920x1080 (16:9)**.

## O que o pipeline faz

Script: [`scripts/finalize_short_film.sh`](scripts/finalize_short_film.sh)

### Imagem

1. **Normalização/upscaling para 1080p 16:9** — `scale` + `crop` proporcional
   (crop/fill), preenchendo todo o quadro e eliminando barras pretas sem
   distorcer a proporção original da imagem.
2. **Correção primária** — `curves=medium_contrast`, uma curva em S suave
   para dar contraste sem estourar sombras/luzes.
3. **Correção seletiva por tom (teal & orange)** — `colorbalance` empurrando
   sombras para ciano/teal e luzes para laranja quente, com meios-tons
   neutros para servir de ponte entre as duas faixas.
4. **Vinheta sutil** — `vignette` para reforçar profundidade de campo sem
   chamar atenção para si.

### Áudio / diálogos

1. **Redução de ruído agressiva** — `afftdn` com piso de ruído (`nf`)
   ajustado para **-30dB** (mais agressivo que o padrão de -50dB).
2. **Passa-baixo** — `lowpass` em 8kHz para remover chiados residuais que
   sobram após a denoise, preservando a faixa de inteligibilidade da fala.
3. **Compressor dinâmico** — `acompressor` com knee suave, detecção RMS e
   attack/release moderados (15ms/200ms), para estabilizar o volume do
   diálogo sem gerar o efeito "robótico" de compressores agressivos.

### Entrega

- Vídeo: H.264 (`libx264`), `yuv420p`, tags de cor `bt709`, CRF/preset
  configuráveis (padrão CRF 16 / preset `slow`, próximo de qualidade de
  mezanino).
- Áudio: AAC 320kbps / 48kHz.
- `faststart` habilitado para streaming/preview imediato.

## Uso

```bash
# Um único arquivo
./scripts/finalize_short_film.sh -i bruto.mp4 -o final.mp4

# Lote (todos os vídeos de uma pasta)
./scripts/finalize_short_film.sh -i brutos/ -o finalizados/

# Ver o comando ffmpeg gerado sem executar
./scripts/finalize_short_film.sh -i bruto.mp4 -o final.mp4 --dry-run
```

Requer `ffmpeg` (e opcionalmente `ffprobe`, usado para detectar se o clipe
tem trilha de áudio) no `PATH`.

## Nota sobre integração com Higgsfield AI

Esta sessão não tem o servidor MCP `https://mcp.higgsfield.ai/mcp` conectado
às ferramentas disponíveis, então a finalização foi implementada como um
pipeline local em `ffmpeg` equivalente à receita descrita (normalização
1080p 16:9, grading teal & orange com curva em S, e tratamento de áudio com
`afftdn`/`lowpass`/`acompressor`). Se o objetivo for rodar o processamento
através da API/MCP da Higgsfield, será preciso conectar esse servidor MCP à
sessão para expor as ferramentas correspondentes.
