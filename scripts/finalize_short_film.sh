#!/usr/bin/env bash
#
# finalize_short_film.sh
#
# Pipeline de finalização de curta-metragem para exibição profissional.
# Normaliza qualquer material bruto para 1920x1080 (16:9), aplica uma
# correção de cor "teal & orange" com curva em S suave e uma vinheta sutil,
# e trata o áudio com redução de ruído agressiva, passa-baixo e compressão
# dinâmica otimizada para diálogos.
#
# Uso:
#   ./finalize_short_film.sh -i entrada.mp4 -o saida.mp4
#   ./finalize_short_film.sh -i pasta_de_brutos/ -o pasta_finalizada/
#
# Opções:
#   -i, --input     Arquivo de vídeo ou diretório com vídeos brutos (obrigatório)
#   -o, --output    Arquivo de saída ou diretório de destino (obrigatório)
#   -c, --crf       Qualidade do H.264 (padrão: 16, quanto menor mais próximo do mezanino)
#   -p, --preset    Preset de encoding do x264 (padrão: slow)
#       --dry-run   Apenas imprime os comandos ffmpeg, sem executá-los
#   -h, --help      Mostra esta ajuda
#
set -euo pipefail

# ---------------------------------------------------------------------------
# Receita de grading e de áudio (documentada para referência do colorista)
# ---------------------------------------------------------------------------

# Vídeo:
#  1) scale + crop proporcional -> preenche o quadro 1920x1080 eliminando
#     barras pretas (crop/fill), sem distorcer a proporção da imagem.
#  2) curves=medium_contrast -> curva em S suave para contraste primário.
#  3) colorbalance -> correção seletiva por tom: sombras puxadas para
#     ciano/teal, meios-tons neutros, luzes puxadas para laranja quente
#     (o clássico "teal & orange" de cinema).
#  4) vignette -> vinheta sutil para reforçar a profundidade de campo.
VIDEO_FILTERS="scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080,curves=medium_contrast,colorbalance=rs=-0.15:gs=0.03:bs=0.14:rm=0.02:gm=0.00:bm=-0.02:rh=0.15:gh=0.04:bh=-0.14,vignette=PI/5"

# Áudio (diálogo/trilha):
#  1) afftdn com piso de ruído (nf) ajustado para -30dB -> redução de ruído
#     mais agressiva que o padrão (-50dB), removendo ruído de fundo/hiss de
#     gravação de campo.
#  2) lowpass em 8kHz -> corta chiados residuais remanescentes acima da
#     faixa útil de inteligibilidade de fala.
#  3) acompressor com knee suave, detecção RMS e attack/release moderados
#     -> estabiliza o volume do diálogo sem gerar o efeito "robótico" de
#     compressores agressivos com attack/release muito rápidos.
AUDIO_FILTERS="afftdn=nf=-30,lowpass=f=8000,acompressor=threshold=0.126:ratio=2.5:attack=15:release=200:knee=6:makeup=2:detection=rms:link=average"

CRF=16
PRESET=slow
DRY_RUN=0
INPUT=""
OUTPUT=""

usage() {
  sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -i|--input) INPUT="$2"; shift 2 ;;
    -o|--output) OUTPUT="$2"; shift 2 ;;
    -c|--crf) CRF="$2"; shift 2 ;;
    -p|--preset) PRESET="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Opção desconhecida: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ -z "$INPUT" || -z "$OUTPUT" ]]; then
  echo "Erro: --input e --output são obrigatórios." >&2
  usage
  exit 1
fi

if ! command -v ffmpeg >/dev/null 2>&1; then
  echo "Erro: ffmpeg não encontrado no PATH." >&2
  exit 1
fi

has_audio_stream() {
  local file="$1"
  command -v ffprobe >/dev/null 2>&1 || { echo "1"; return; }
  ffprobe -v error -select_streams a -show_entries stream=codec_type \
    -of csv=p=0 "$file" 2>/dev/null | grep -q audio && echo "0" || echo "1"
}

process_file() {
  local in_file="$1"
  local out_file="$2"

  mkdir -p "$(dirname "$out_file")"

  local no_audio
  no_audio="$(has_audio_stream "$in_file")"

  local cmd=(ffmpeg -y -i "$in_file" -vf "$VIDEO_FILTERS")

  if [[ "$no_audio" == "0" ]]; then
    cmd+=(-af "$AUDIO_FILTERS" -c:a aac -b:a 320k -ar 48000)
  else
    cmd+=(-an)
  fi

  cmd+=(
    -c:v libx264 -crf "$CRF" -preset "$PRESET"
    -pix_fmt yuv420p
    -color_primaries bt709 -color_trc bt709 -colorspace bt709
    -movflags +faststart
    "$out_file"
  )

  echo "-> ${in_file} => ${out_file}"
  printf '   %q ' "${cmd[@]}"; echo

  if [[ "$DRY_RUN" -eq 0 ]]; then
    "${cmd[@]}"
  fi
}

if [[ -d "$INPUT" ]]; then
  mkdir -p "$OUTPUT"
  shopt -s nullglob nocaseglob
  files=("$INPUT"/*.mp4 "$INPUT"/*.mov "$INPUT"/*.mxf "$INPUT"/*.avi "$INPUT"/*.mkv)
  shopt -u nullglob nocaseglob
  if [[ ${#files[@]} -eq 0 ]]; then
    echo "Nenhum arquivo de vídeo encontrado em: $INPUT" >&2
    exit 1
  fi
  for f in "${files[@]}"; do
    base="$(basename "$f")"
    name="${base%.*}"
    process_file "$f" "${OUTPUT%/}/${name}_finalizado.mp4"
  done
else
  if [[ ! -f "$INPUT" ]]; then
    echo "Arquivo de entrada não encontrado: $INPUT" >&2
    exit 1
  fi
  process_file "$INPUT" "$OUTPUT"
fi
