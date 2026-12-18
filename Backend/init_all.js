import pg from 'pg';
import dotenv from 'dotenv';
import path from 'path';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
dotenv.config({ path: path.join(__dirname, '.env') });

const { Client } = pg;

async function setup() {
    const host = process.env.PGHOST || 'localhost';
    const port = parseInt(process.env.PGPORT || '5432', 10);
    const user = process.env.PGUSER || 'postgres';
    const password = process.env.PGPASSWORD;
    if (!password) {
        throw new Error('PGPASSWORD is required by init_all.js. Set it in Backend/.env before creating the database.');
    }
    const dbName = process.env.PGDATABASE || 'cafe_db';
    if (!/^[a-zA-Z_][a-zA-Z0-9_]{0,62}$/.test(dbName)) {
        throw new Error(`Invalid database name: ${dbName}`);
    }

    console.log(`Connecting to PostgreSQL as ${user} at ${host}:${port}...`);
    const client = new Client({
        host,
        port,
        user,
        password,
        database: 'postgres'
    });

    try {
        await client.connect();
        console.log('✅ Connected to PostgreSQL server.');

        const checkDb = await client.query('SELECT 1 FROM pg_database WHERE datname = $1', [dbName]);
        if (checkDb.rowCount === 0) {
            console.log(`Creating database "${dbName}"...`);
            await client.query(`CREATE DATABASE "${dbName}"`);
            console.log(`✅ Database "${dbName}" created successfully!`);
        } else {
            console.log(`ℹ️ Database "${dbName}" already exists.`);
        }
    } catch (err) {
        console.error('❌ Error during setup:', err.message);
        throw err;
    } finally {
        await client.end();
    }

    // Now import and run initDb from db.js
    console.log('Running initDb()...');
    const { initDb } = await import('./db.js');
    await initDb();
    console.log('✅ All tables initialized successfully!');
    process.exit(0);
}

setup().catch((e) => {
    console.error(e);
    process.exit(1);
});

