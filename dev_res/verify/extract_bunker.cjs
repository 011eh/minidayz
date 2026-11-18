const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.resolve(__dirname, '../..');
const SOURCE = 'origin/others/文档/datajs_export/';
const OBJECT = { FLOOR: 779, WALLS: 781, DOOR: 782, EXIT: 790, SPAWN: 791, CRATE: 792, BOX: 793 };
const POOL = { 51: 'bunker_supplies', 52: 'bunker_equipment', 53: 'bunker_special' };
const INSTANCE = { WORLD: 0, TYPE: 1, PROPERTIES: 5 };
const WORLD = { WIDTH: 3, HEIGHT: 4, TILEMAP: 13 };
const TILEMAP = { WIDTH: 0, HEIGHT: 1, DATA: 2 };
const PROPERTIES = { TILE_WIDTH: 1, TILE_HEIGHT: 2 };
const SPRITE = { ANIMATIONS: 7, FRAMES: 7, X: 2, Y: 3, WIDTH: 4, HEIGHT: 5, HOT_X: 7, HOT_Y: 8, POLYGON: 10 };
const COLLISION_POLYGONS = 13;
const ORIGINAL_TILEMAP_ORIGIN = [2306, 17464];
const ORIGINAL_PLAYER_SPAWN = [8425, 18450];
const ORIGINAL_EXIT_OFFSET = [6135, 897];
const id = value => `t${value}`;
const read = relative => fs.readFileSync(path.join(ROOT, relative), 'utf8').replace(/^\uFEFF/, '');
const object = value => JSON.parse(read(`${SOURCE}objects/object_${value}.json`));

function instances(value, type, into = []) {
  if (!Array.isArray(value)) return into;
  if (value[INSTANCE.TYPE] === type && Array.isArray(value[INSTANCE.WORLD])) into.push(value);
  for (const child of value) if (Array.isArray(child)) instances(child, type, into);
  return into;
}

function layer(project, type) {
  const candidates = instances(project, type);
  if (candidates.length !== 1) throw new Error(`Expected one ${id(type)} tilemap instance, got ${candidates.length}`);
  const instance = candidates[0];
  const data = instance[INSTANCE.WORLD][WORLD.TILEMAP];
  const tileSize = [instance[INSTANCE.PROPERTIES][PROPERTIES.TILE_WIDTH], instance[INSTANCE.PROPERTIES][PROPERTIES.TILE_HEIGHT]];
  const width = Math.ceil(instance[INSTANCE.WORLD][WORLD.WIDTH] / tileSize[0]);
  const height = Math.ceil(instance[INSTANCE.WORLD][WORLD.HEIGHT] / tileSize[1]);
  const cells = [];
  for (const token of data[TILEMAP.DATA].split(',')) {
    const [count, tile] = token.includes('x') ? token.split('x').map(Number) : [1, Number(token)];
    if (!Number.isInteger(count) || count < 1 || !Number.isInteger(tile)) throw new Error('Invalid tile run');
    for (let repeat = 0; repeat < count; repeat++) cells.push(tile);
  }
  if (cells.length !== data[TILEMAP.WIDTH] * data[TILEMAP.HEIGHT]) throw new Error('Tile run coverage differs from declared data bounds');
  const cropped = [];
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) cropped.push(cells[y * data[TILEMAP.WIDTH] + x]);
  return { width, height, tile_size: tileSize, cells: cropped };
}

function sprite(type) {
  return object(type)[SPRITE.ANIMATIONS][0][SPRITE.FRAMES].map(frame => ({
    region: [frame[SPRITE.X], frame[SPRITE.Y], frame[SPRITE.WIDTH], frame[SPRITE.HEIGHT]],
    offset: [-frame[SPRITE.WIDTH] * frame[SPRITE.HOT_X], -frame[SPRITE.HEIGHT] * frame[SPRITE.HOT_Y]],
    polygon: frame[SPRITE.POLYGON],
  }));
}

function layouts() {
  const lines = read(`${SOURCE}game_events.decoded.txt`).split('\n');
  const start = lines.findIndex(line => line.includes('OnFunction("Bunker_generate")'));
  if (start < 0) throw new Error('Missing bunker generation function');
  const result = [1, 2, 3].map(depth => ({ depth, doors: [], crates: [], boxes: [], spawn_points: [] }));
  const manifest = ['depth,kind,index,x,y,source_line,frame,locked,pool'];
  let depth = 0;
  let last;
  for (let index = start + 1; index < lines.length; index++) {
    const line = lines[index];
    if (line.includes('CompareVar(Difficulty,')) break;
    const branch = line.match(/CompareParam\(0, =, ([123])\)/);
    if (branch) depth = Number(branch[1]);
    if (!depth) continue;
    const created = line.match(/CreateObject\(t(\d+), "items_on_ground", \(HotspotX \+ (\d+)\), \(HotspotY \+ (\d+)\)\)/);
    if (created) {
      const type = Number(created[1]);
      const kind = { [OBJECT.DOOR]: 'doors', [OBJECT.CRATE]: 'crates', [OBJECT.BOX]: 'boxes', [OBJECT.SPAWN]: 'spawn_points' }[type];
      if (!kind) throw new Error(`Unexpected bunker object ${id(type)}`);
      last = { position: [Number(created[2]), Number(created[3])], source_line: index + 1 };
      if (type === OBJECT.DOOR) { last.frame = 0; last.locked = false; }
      const entries = result[depth - 1][kind];
      entries.push(last);
    }
    if (line.includes(`${id(OBJECT.DOOR)}.Sprite:act.SetAnimFrame(1)`)) last.frame = 1;
    if (line.includes(`${id(OBJECT.DOOR)}.Sprite:act.SetBoolInstanceVar(iv[1], combo#1)`)) last.locked = true;
    const pool = line.match(new RegExp(`${id(OBJECT.BOX)}\\.Sprite:act.SetInstanceVar\\(iv\\[0\\], (\\d+)\\)`));
    if (pool) {
      last.pool = POOL[Number(pool[1])];
      if (!last.pool) throw new Error(`Unnamed bunker loot pool ${pool[1]}`);
    }
  }
  const expected = [[16, 6, 6, 5, 2], [16, 18, 14, 12, 3], [16, 31, 24, 21, 0]];
  for (let index = 0; index < result.length; index++) {
    const row = result[index];
    const counts = [row.doors.length, row.crates.length, row.boxes.length, row.spawn_points.length, row.doors.filter(door => door.locked).length];
    if (JSON.stringify(counts) !== JSON.stringify(expected[index])) throw new Error(`Bunker depth ${row.depth} coverage changed: ${counts}`);
    if (row.boxes.some(box => !box.pool)) throw new Error('Bunker box is missing a named pool');
    for (const kind of ['doors', 'crates', 'boxes', 'spawn_points']) row[kind].forEach((entry, position) => {
      manifest.push([row.depth, kind, position, ...entry.position, entry.source_line, entry.frame ?? '', entry.locked ?? '', entry.pool ?? ''].join(','));
      delete entry.source_line;
    });
    console.log(`BUNKER_SOURCE depth=${row.depth} doors=${counts[0]} crates=${counts[1]} boxes=${counts[2]} spawns=${counts[3]} locked=${counts[4]}`);
  }
  fs.writeFileSync(path.join(ROOT, 'dev_res/verify/bunker_layout_manifest.csv'), manifest.join('\n') + '\n');
  return result;
}

try {
  const project = JSON.parse(read('origin/original_docs/data.js')).project;
  const data = {
    floor: layer(project, OBJECT.FLOOR), walls: layer(project, OBJECT.WALLS),
    wall_polygons: object(OBJECT.WALLS)[COLLISION_POLYGONS],
    sprites: { doors: sprite(OBJECT.DOOR), crates: sprite(OBJECT.CRATE), boxes: sprite(OBJECT.BOX), exit: sprite(OBJECT.EXIT) },
    layouts: layouts(), spawn_position: ORIGINAL_PLAYER_SPAWN.map((value, index) => value - ORIGINAL_TILEMAP_ORIGIN[index]), exit_position: ORIGINAL_EXIT_OFFSET,
  };
  fs.writeFileSync(path.join(ROOT, 'dev_res/verify/bunker_source.json'), JSON.stringify(data) + '\n');
  console.log(`BUNKER_TILES width=${data.floor.width} height=${data.floor.height} tile_size=${data.floor.tile_size} source_cells_complete=true`);
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
