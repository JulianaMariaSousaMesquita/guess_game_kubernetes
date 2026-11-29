-- Executado pelo Postgres apenas na PRIMEIRA inicialização do volume (banco vazio).
-- Mesmo esquema que a aplicação cria em repository/postgres.py.
--
-- Por que existe? Com várias réplicas do backend subindo ao mesmo tempo, todas executam
-- "CREATE TABLE IF NOT EXISTS" no mesmo instante, o que pode gerar erro de concorrência
-- no Postgres. Criando a tabela antes, o comando da aplicação vira um "não faz nada" seguro.
CREATE TABLE IF NOT EXISTS game (
    game_id  TEXT PRIMARY KEY,
    password TEXT,
    attempts INTEGER
);
