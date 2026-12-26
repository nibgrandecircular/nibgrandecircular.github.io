P="psql -q -v ON_ERROR_STOP=1 -h localhost -p 5433 -U postgres"
$P -c "drop database if exists kids with (force)" -c "create database kids" 2>/dev/null; $P kids -f /home/claude/app/base.sql && $P kids -f /home/claude/app/kids/banco/001_base.sql && echo banco ok
