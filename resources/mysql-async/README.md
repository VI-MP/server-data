# mysql-async

[English](#english) · [Español](#español) · [Português](#português) · [Français](#français) · [Deutsch](#deutsch)

## English

mysql-async's API (`MySQL.Async`, `MySQL.Sync`) on VI:MP's built-in database, for older resources that load `@mysql-async/lib/MySQL.lua`. It is the same database as VI:MP's `oxmysql`: SQLite, in `vimp.db` beside `server.cfg`, with no MySQL server to install.

- `MySQL.Async.fetchAll`, `fetchSingle`, `fetchScalar`, `insert`, `execute`, `transaction`, `prepare`, `store` and the `MySQL.Sync` forms.
- Needs `oxmysql`: start it first.
- For new resources, prefer `oxmysql`.

```
ensure oxmysql
ensure mysql-async
```

## Español

La API de mysql-async (`MySQL.Async`, `MySQL.Sync`) sobre la base de datos propia de VI:MP, para recursos antiguos que cargan `@mysql-async/lib/MySQL.lua`. Es la misma base de datos que el `oxmysql` de VI:MP: SQLite, en `vimp.db` junto a `server.cfg`, sin servidor MySQL que instalar.

- `MySQL.Async.fetchAll`, `fetchSingle`, `fetchScalar`, `insert`, `execute`, `transaction`, `prepare`, `store` y las formas `MySQL.Sync`.
- Necesita `oxmysql`: inícialo antes.
- Para recursos nuevos, mejor `oxmysql`.

```
ensure oxmysql
ensure mysql-async
```

## Português

A API do mysql-async (`MySQL.Async`, `MySQL.Sync`) sobre o banco de dados próprio do VI:MP, para recursos antigos que carregam `@mysql-async/lib/MySQL.lua`. É o mesmo banco do `oxmysql` do VI:MP: SQLite, em `vimp.db` ao lado de `server.cfg`, sem servidor MySQL para instalar.

- `MySQL.Async.fetchAll`, `fetchSingle`, `fetchScalar`, `insert`, `execute`, `transaction`, `prepare`, `store` e as formas `MySQL.Sync`.
- Precisa do `oxmysql`: inicie-o antes.
- Para recursos novos, prefira `oxmysql`.

```
ensure oxmysql
ensure mysql-async
```

## Français

L'API de mysql-async (`MySQL.Async`, `MySQL.Sync`) sur la base de données intégrée de VI:MP, pour les anciennes ressources qui chargent `@mysql-async/lib/MySQL.lua`. C'est la même base que l'`oxmysql` de VI:MP : SQLite, dans `vimp.db` à côté de `server.cfg`, sans serveur MySQL à installer.

- `MySQL.Async.fetchAll`, `fetchSingle`, `fetchScalar`, `insert`, `execute`, `transaction`, `prepare`, `store` et les formes `MySQL.Sync`.
- Nécessite `oxmysql` : démarrez-le avant.
- Pour les nouvelles ressources, préférez `oxmysql`.

```
ensure oxmysql
ensure mysql-async
```

## Deutsch

Die API von mysql-async (`MySQL.Async`, `MySQL.Sync`) auf der eingebauten Datenbank von VI:MP, für ältere Ressourcen, die `@mysql-async/lib/MySQL.lua` laden. Es ist dieselbe Datenbank wie das `oxmysql` von VI:MP: SQLite, in `vimp.db` neben `server.cfg`, ohne MySQL-Server.

- `MySQL.Async.fetchAll`, `fetchSingle`, `fetchScalar`, `insert`, `execute`, `transaction`, `prepare`, `store` und die `MySQL.Sync`-Formen.
- Braucht `oxmysql`: zuerst starten.
- Für neue Ressourcen besser `oxmysql` verwenden.

```
ensure oxmysql
ensure mysql-async
```
