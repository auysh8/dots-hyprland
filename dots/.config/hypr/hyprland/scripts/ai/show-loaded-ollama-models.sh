#!/usr/bin/env bash

# Identifies running Ollama models using Ollama's native /api/ps HTTP endpoint.

# Global Vars
ollama_url="http://localhost"
port="11434"
json_out=""

# Parse arguments
while [ "$#" -gt 0 ]; do
  case $1 in
    -h|--help)
      echo
      echo " Identifies running Ollama models using Ollama's native /api/ps HTTP endpoint."
      echo
      echo " Usage: $0 [options]"
      echo
      echo " Options:"
      echo "  -j, --json_output        Prints result as a json array. Other output disabled. (Default: false)"
      echo "  -p, --port [port number] Specify Ollama Server port (Default: 11434)"
      echo "  -u, --ollama_url [url]   Specify Ollama Server URL (Default: http://localhost)"
      echo
      echo " Dependencies: curl, jq"
      exit 0
      ;;
    -j|--json_output)
      json_out=1
      shift 1
      ;;
    -u|--ollama_url)
      ollama_url="$2"
      shift 2
      ;;
    -p|--port)
      port="$2"
      shift 2
      ;;
    *)
      echo "Unknown option: $1"
      exit 1
      ;;
  esac
done

response=$(curl -s --fail --max-time 2 "${ollama_url}:${port}/api/ps")
if [ $? -ne 0 ] || [ -z "$response" ]; then
  if [ -n "$json_out" ]; then
    echo "[]"
  else
    echo -e "\nCould not connect to Ollama at ${ollama_url}:${port}. Check parameters and ensure Ollama is running.\n"
  fi
  exit 1
fi

models_json=$(printf '%s' "$response" | jq -c '[.models[]? | {model: (.model // .name), name: .name, size: .size, size_vram: .size_vram, expires_at: .expires_at}]')
count=$(printf '%s' "$models_json" | jq 'length')

if [ -n "$json_out" ]; then
  echo "$models_json"
else
  if [ "$count" -eq 0 ]; then
    echo -e "\n\n Warning: No running Ollama models detected!\n"
  else
    echo -e "\nModel Found: \n $(printf '%s' "$models_json" | jq '.') \n"
  fi
fi
