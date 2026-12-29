# Generic services

Obsidian LiveSync uses CouchDB 3.3.3. Restore the actual old /data/obsidian/data and /data/obsidian/config to data/prod/obsidian/{data,config}, not the empty legacy infra/data directory. A fresh CouchDB is not a complete LiveSync configuration; configure the database and CORS as required before enabling clients.
