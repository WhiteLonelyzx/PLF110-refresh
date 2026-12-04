const { DatabaseSync } = require('node:sqlite');
const db = new DatabaseSync('C:/pt/lsp_mod.db');
const tables = db.prepare("SELECT name, sql FROM sqlite_master WHERE type='table'").all();
for (const t of tables) console.log('--- ' + t.name + '\n' + t.sql);
try { console.log('modules:', JSON.stringify(db.prepare('SELECT * FROM modules').all(), null, 1)); } catch (e) { console.log('modules err', e.message); }
try { console.log('scope:', JSON.stringify(db.prepare('SELECT * FROM scope').all(), null, 1)); } catch (e) { console.log('scope err', e.message); }
db.close();
