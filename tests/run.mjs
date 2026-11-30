import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { Lua } from 'wasmoon-lua5.1';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
process.chdir(root);
async function check(directory, version, flag, test) {
    const toc = fs.readFileSync(path.join(directory, 'FellowshipOfForever.toc'), 'utf8').trim().split(/\r?\n/);
    assert.ok(toc.includes('## Interface: 16001') && toc.includes('## Version: ' + version));
    const files = toc.filter(line => line && !line.startsWith('#'))
        .map(file => path.normalize(path.join(directory, file).replaceAll('\\', path.sep)));
    const lua = await Lua.create();
    try {
        const loaded = [];
        lua.ctx.readAddonFile = (name) => {
            const normalized = path.normalize(name.replaceAll('\\', path.sep));
            assert.ok(files.includes(normalized), 'Unexpected addon file: ' + name);
            if (!loaded.includes(normalized)) loaded.push(normalized);
            return fs.readFileSync(normalized, 'utf8');
        };
        const setup = `assert(_VERSION=="Lua 5.1")
function loadfile(name) return loadstring(readAddonFile(name), "@"..name) end
arg={${JSON.stringify(directory)},${JSON.stringify(flag)}}\n`;
        await lua.doString(setup + fs.readFileSync(path.join('tests', test), 'utf8'));
        assert.deepEqual(loaded, files);
        console.log(version + ' / ' + test + ' passed');
    } finally {
        lua.global.close();
    }
}

await check('FellowshipOfForever', '1.0.0-beta.4', 'completion', 'journal-smoke.lua');
await check('FellowshipOfForever', '1.0.0-beta.4', 'completion', 'completion.lua');
await check('releases/1.0.0-beta.4/FellowshipOfForever', '1.0.0-beta.4',
    'completion', 'journal-smoke.lua');
await check('releases/1.0.0-beta.4/FellowshipOfForever', '1.0.0-beta.4',
    'completion', 'completion.lua');
