// node tests/generate.cjs <Kerosene checkout>. Pinned revision and license in README.
const fs = require('node:fs')
const path = require('node:path')
const read = name => fs.readFileSync(path.join(process.argv[2], name), 'utf8')
const write = (name, text) => fs.writeFileSync(path.join(__dirname, '..', name), text)
const source = '-- Derived from ACDevkit/Kerosene (MIT). See LICENSE-Kerosene.txt and tests/generate.cjs.\n'
const models = new Map()
for (const line of read('data/peds.txt').split(/\r?\n/)) {
    const [group, model] = line.split('|')
    if (!model || !/^[a-z0-9_]+$/.test(model)) continue
    if (/^(#|Animals|Mannequins|Arcade Games|Player & Protagonists)/.test(group)) continue
    if (/(^|_)(kid|baby|child|teen|corpse|dummy|dead)(_|$)/.test(model)) continue
    models.set(model, group)
}
const items = new Map()
const table = read('src/wardrobe_catalog.inc').split('static const CatItem kItems[] = {')[1].split('};')[0]
for (const [, id, group, gender, flags, slot] of table.matchAll(/\{0x([A-F0-9]{8})u, (\d+), \d+, \d+, (\d+), (\d+), (\d+)\}/g)) {
    // No game text, unassigned slots, unused items or whole outfit recipes.
    if ([29,30,42].includes(+group) || (+flags & 16)) continue
    items.set(id, [group, gender, slot])
}
if (models.size < 1000 || items.size < 4000) throw Error('Check the upstream format')
write('models.lua', source+'StudioModels = {\n'+[...models].map(([k,v])=>'    ["'+k+'"] = "' +v+'",').join('\n')+'\n}\n')
write('pieces.lua', source+'-- Hex item ID -> {display category, fit (0 either, 1 male, 2 female), replacement slot}\nStudioPieces = {\n'+[...items].map(([k,v])=>'    ["'+k+'"] = {' +v.join(', ')+'},').join('\n')+'\n}\n')
write('LICENSE-Kerosene.txt', read('LICENSE').trimEnd()+'\n')
console.log(models.size, items.size, new Set([...items.values()].map(row=>row[0])).size)
