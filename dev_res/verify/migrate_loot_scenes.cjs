const fs = require('fs');
const path = require('path');
const keys = {
  1: 'food', 2: 'household', 3: 'clothing', 4: 'general', 5: 'tools',
  6: 'medical', 7: 'large_general', 8: 'police_ammo', 9: 'advanced_military',
  10: 'farm', 11: 'military', 12: 'police_equipment', 13: 'large_household',
  14: 'supermarket', 15: 'rare_military', 16: 'small_misc', 17: 'vending',
  18: 'armory', 19: 'gun_rack', 20: 'household_variant', 21: 'elite_military',
  51: 'bunker_supplies', 52: 'bunker_equipment',
  101: 'vehicle_civilian', 102: 'vehicle_utility', 103: 'vehicle_police',
  111: 'hunter_weapons', 112: 'hunter_supplies', 113: 'hunter_meat'
};
const read = p => fs.readFileSync(p, 'utf8').replace(/\r\n/g, '\n');
const write = (p, s) => fs.writeFileSync(p, s);
function uidFor(resourcePath) {
  const local = resourcePath.replace(/^res:\/\//, '');
  const uid = local.endsWith('.gd') ? read(local + '.uid').trim() : read(local).match(/^\[gd_resource[^\n]*uid="([^"]+)"/)[1];
  return uid;
}
function scan(dir) {
  return fs.readdirSync(dir, {withFileTypes:true}).flatMap(e => e.isDirectory() ? scan(path.join(dir,e.name)) : [path.join(dir,e.name)]);
}
let changed=0;
for(const file of [...scan('environment'), 'loot/loot_point.tscn']) {
  if(!file.endsWith('.tscn')) continue;
  let s=read(file), before=s;
  const declarations=new Set();
  s=s.replace(/^pool_id = (\d+)$/gm,(_,id)=>{
    if(!keys[id]) throw new Error('Unknown loot pool selector in '+file);
    declarations.add(keys[id]);
    return 'pool = ExtResource("loot_pool_'+keys[id]+'")';
  });
  if(file !== 'loot/loot_point.tscn') {
    s=s.replace(/(\[node name="LootPoint[^\n]*\]\n)(?!container =)/g,'$1container = NodePath("../..")\n');
    s=s.replace(/\[node name="LootPoint([^\n]*)\]/g,(header)=>header.includes('node_paths=') ? header : header.slice(0,-1)+' node_paths=PackedStringArray("container")]');
  }
  const positions=s.match(/^appearance_positions = PackedVector2Array\(([^\n]+)\)$/m);
  const pools=s.match(/^appearance_pools = PackedInt32Array\(([^\n]+)\)$/m);
  if(positions && pools) {
    const coords=positions[1].split(',').map(Number), poolIds=pools[1].split(',').map(Number);
    let subs='';
    poolIds.forEach((id,i)=>{
      declarations.add(keys[id]);
      subs+=`[sub_resource type="Resource" id="vehicle_variant_${i}"]\nscript = ExtResource("vehicle_variant")\ndisplay_name = "${path.basename(file,'.tscn')} variant ${i+1}"\nsprite_row = ${i}\nloot_position = Vector2(${coords[i*2]}, ${coords[i*2+1]})\nloot_pool = ExtResource("loot_pool_${keys[id]}")\n\n`;
    });
    s=s.replace(positions[0]+'\n','').replace(pools[0]+'\n','');
    s=s.replace(/^(\[node [^\n]*instance=[^\n]+\]\n)/m,'$1variants = Array[ExtResource("vehicle_variant")](['+poolIds.map((_,i)=>'SubResource("vehicle_variant_'+i+'")').join(', ')+'])\n');
    s=s.replace(/(?=\[node )/,subs);
    s=s.replace(/(?=\[(?:sub_resource|node) )/,`[ext_resource type="Script" uid="${uidFor('res://environment/objects/vehicle_variant.gd')}" path="res://environment/objects/vehicle_variant.gd" id="vehicle_variant"]\n\n`);
  }
  if(s.includes('loot_pool_')) {
    const header=[...declarations].map(key=>`[ext_resource type="Resource" uid="${uidFor('res://loot/pools/'+key+'.tres')}" path="res://loot/pools/${key}.tres" id="loot_pool_${key}"]`).join('\n');
    if(header) s=s.replace(/(?=\[(?:sub_resource|node) )/,header+'\n\n');
  }
  s=s.replace(/^frame_candidates = PackedInt32Array\(([^\n]*)\)$/gm,'frame_candidates = Array[int]([$1])');
  if(s!==before){write(file,s);changed++;}
}
console.log('LOOT_SCENES_MIGRATED='+changed);
