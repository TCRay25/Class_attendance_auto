const fs = require('node:fs');
const path = require('node:path');

/**
 * Lightweight, zero-dependency .env loader for Node.js
 */
function loadEnv() {
  const candidates = [
    path.join(__dirname, '../../.env'), // backend/.env
    path.join(__dirname, '../../../.env'), // root .env
    path.join(process.cwd(), '.env'),
    path.join(process.cwd(), 'backend/.env')
  ];

  for (const envPath of candidates) {
    if (fs.existsSync(envPath)) {
      try {
        const content = fs.readFileSync(envPath, 'utf8');
        const lines = content.split('\n');
        for (const line of lines) {
          const trimmed = line.trim();
          if (trimmed && !trimmed.startsWith('#')) {
            const eqIdx = trimmed.indexOf('=');
            if (eqIdx !== -1) {
              const key = trimmed.substring(0, eqIdx).trim();
              let val = trimmed.substring(eqIdx + 1).trim();
              if ((val.startsWith('"') && val.endsWith('"')) || (val.startsWith("'") && val.endsWith("'"))) {
                val = val.substring(1, val.length - 1);
              }
              if (process.env[key] === undefined) {
                process.env[key] = val;
              }
            }
          }
        }
        break;
      } catch (err) {
        // Silently skip if reading error
      }
    }
  }
}

loadEnv();

module.exports = { loadEnv };
