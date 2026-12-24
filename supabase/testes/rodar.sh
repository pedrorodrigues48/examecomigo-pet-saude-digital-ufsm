#!/usr/bin/env bash
# Testa o banco.sql num Postgres local que imita o Supabase.
#
#   PSQL="psql -h localhost -U postgres" bash supabase/testes/rodar.sh
#   PSQL="docker exec -i medcloud-pg psql -U postgres" bash supabase/testes/rodar.sh
#
# Cria (e apaga no fim) o banco medcloud_teste. Nunca aponte para o Supabase de verdade.
set -euo pipefail
cd "$(dirname "$0")/.."

PSQL=${PSQL:-psql}
BANCO=medcloud_teste

aplicar() {  # lê o SQL da entrada, para no primeiro erro
  PGOPTIONS="-c client_min_messages=warning" $PSQL -X -q -o /dev/null -v ON_ERROR_STOP=1 -d "$BANCO"
}
rodar() {
  echo "== $1"
  aplicar < "$1"
}

$PSQL -X -q -d postgres -c "drop database if exists $BANCO" -c "create database $BANCO"

rodar testes/supabase_local.sql
rodar testes/dados_iniciais.sql
rodar banco.sql

echo "== conta_laboratorio.sql"
if aplicar < conta_laboratorio.sql 2>/dev/null; then echo "ERRO: aceitou o e-mail de exemplo"; exit 1; fi
sed "/-- TROCAR/s/laboratorio@exemplo.com/lab@teste.br/" conta_laboratorio.sql | aplicar

rodar testes/teste_banco.sql

$PSQL -X -q -d postgres -c "drop database $BANCO"
echo "Tudo certo."
