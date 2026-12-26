P="psql -q -v ON_ERROR_STOP=1 -h localhost -p 5433 -U postgres"
$P -c "drop database if exists kids with (force)" -c "create database kids" 2>/dev/null; $P kids -f ./base.sql && $P kids -f ./kids/banco/001_base.sql && $P kids -f ./kids/banco/002_senha.sql && $P kids -f ./kids/banco/003_ficha_professor.sql && $P kids -f ./kids/banco/004_presenca.sql && echo banco ok
