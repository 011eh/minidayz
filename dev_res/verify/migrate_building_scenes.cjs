const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '../..');
const directory = path.join(root, 'environment/building');
const records = JSON.parse(fs.readFileSync(path.join(__dirname, 'fixtures/building_geometry.json'), 'utf8'));
const vector = a => `Vector2(${a.join(', ')})`;
const sections = text => text.replace(/\r\n/g, '\n').split(/\n(?=\[)/);
let changed = 0;

for (const [file, record] of Object.entries(records)) {
	const target = path.join(directory, file);
	const before = fs.readFileSync(target, 'utf8');
	if (!before.includes('[node name="VisibleNotifier"')) continue;
	const parts = sections(before);
	const additions = [];
	const resources = [];
	for (let index = 0; index < record.interior.length; index++) {
		const rect = record.interior[index];
		const id = `RectangleShape2D_interior_${index + 1}`;
		resources.push(`[sub_resource type="RectangleShape2D" id="${id}"]\nsize = ${vector(rect.slice(2))}\n`);
		for (const parent of ['InteriorZone', 'HeatSource'])
			additions.push(`[node name="Shape${index + 1}" type="CollisionShape2D" parent="${parent}"]\nposition = ${vector([rect[0] + rect[2] / 2, rect[1] + rect[3] / 2])}\nshape = SubResource("${id}")\n`);
	}
	const roof = record.roof;
	resources.push(`[sub_resource type="RectangleShape2D" id="RectangleShape2D_roof"]\nsize = ${vector(roof.slice(2))}\n`);
	additions.push(`[node name="Shape" type="CollisionShape2D" parent="RoofZone"]\nposition = ${vector([roof[0] + roof[2] / 2, roof[1] + roof[3] / 2])}\nshape = SubResource("RectangleShape2D_roof")\n`);
	const kept = [];
	for (let part of parts) {
		if (/^\[node /.test(part)) {
			const name = part.match(/name="([^"]+)"/)[1];
			const parent = part.match(/parent="([^"]+)"/)?.[1];
			if (name === 'VisibleNotifier' || name === 'InteriorArea' || parent?.startsWith('Inside/InteriorArea')) continue;
			if (record.doors.some(d => parent === d.name || parent?.startsWith(d.name + '/'))) continue;
			part = part.replace('name="Buliding"', 'name="Building"')
				.replace(/^heat_rects = .*\n/gm, '').replace(/^building_sprites = .*\n/gm, '');
			const door = parent === '.' && record.doors.find(d => d.name === name);
			if (door) {
				const first = door.leaves[0];
				part += `\nleaf_length = ${first.b[0]}\nleaf_rise = ${first.b[1]}\nleaf_offset = ${vector(first.position)}\n`;
				if (door.leaves.length === 2)
					part += `double_leaf = true\nsecond_leaf_offset = ${vector(door.leaves[1].position)}\n`;
				if (door.leaves.length === 2 && Math.abs(door.leaves[1].b[0]) !== first.b[0])
					part += `second_leaf_length = ${Math.abs(door.leaves[1].b[0])}\n`;
				part += `interaction_offset = ${vector(door.interaction_offset)}\ninteraction_radius = ${door.interaction_radius}\ninteraction_length = ${door.interaction_length}\ninteraction_rotation = ${door.interaction_rotation}\n`;
				if (file === 'fire_station.tscn' || file.startsWith('garage_')) part += 'metal_sound = true\n';
			}
		}
		if (/^\[editable path="Door/.test(part)) continue;
		kept.push(part.trimEnd());
	}
	const firstNode = kept.findIndex(part => part.startsWith('[node '));
	kept.splice(firstNode, 0, ...resources.map(s => s.trimEnd()));
	kept.push(...additions.map(s => s.trimEnd()));
	let after = kept.join('\n\n') + '\n';
	after = after.replace(/\[sub_resource [^\n]*id="([^"]+)"\][\s\S]*?(?=\n\[|$)/g, (section, id) =>
		after.includes(`SubResource("${id}")`) ? section : '');
	for (const match of before.matchAll(/^\[node [^\r\n]+unique_id=(\d+)[^\r\n]*\]$/gm)) {
		const name = match[0].match(/name="([^"]+)"/)[1];
		const parent = match[0].match(/parent="([^"]+)"/)?.[1];
		let targetName, targetParent;
		if (name === 'InteriorArea') [targetName, targetParent] = ['InteriorZone', '.'];
		else if (name === 'VisibleNotifier') [targetName, targetParent] = ['RoofZone', '.'];
		else if (parent === 'Inside/InteriorArea') [targetName, targetParent] = ['Shape1', 'InteriorZone'];
		else continue;
		const header = [...after.matchAll(/^\[node [^\n]+\]$/gm)].find(m =>
			m[0].includes(`name="${targetName}"`) && m[0].includes(`parent="${targetParent}"`));
		if (header) after = after.replace(header[0], header[0].replace(/ unique_id=\d+/, '').replace(/\]$/, ` unique_id=${match[1]}]`));
		else after += `\n[node name="${targetName}" parent="${targetParent}" unique_id=${match[1]}]\n`;
	}
	after = after.replace(/\n{3,}/g, '\n\n');
	fs.writeFileSync(target, after);
	changed++;
}
console.log(`BUILDING_SCENES_MIGRATED=${changed}`);

const basePath = path.join(directory, 'building.tscn');
let base = fs.readFileSync(basePath, 'utf8');
if (base.includes('[node name="InteriorArea"')) {
	base = base.replace(/\[node name="InteriorArea"[\s\S]*?(?=\n\[node name="Outside")/, '')
		.replace(/\[node name="VisibleNotifier"[\s\S]*$/, '')
		.replace(/^building_sprites = .*\r?\n/gm, '')
		.replace('unique_id=265607423]\n', 'unique_id=265607423]\ny_sort_enabled = true\n')
		.replace('collision_mask = 2', 'collision_mask = 0');
	const firstNode = base.indexOf('[node ');
	base = base.slice(0, firstNode) + '[ext_resource type="Script" path="res://environment/components/origin_region.gd" id="roof_region"]\n\n' + base.slice(firstNode);
	base += `[node name="InteriorZone" type="Area2D" parent="." unique_id=1786865532]
collision_layer = 0
collision_mask = 32
monitorable = false
script = ExtResource("decoration_region")

[node name="HeatSource" type="Area2D" parent="." unique_id=540554186]
collision_layer = 16
collision_mask = 0
monitoring = false
script = ExtResource("heat_source")
is_eave = true

[node name="RoofZone" type="Area2D" parent="." unique_id=1619714956]
collision_layer = 0
collision_mask = 32
monitorable = false
script = ExtResource("roof_region")
`;
	fs.writeFileSync(basePath, base);
}
for (const name of ['door.tscn', 'door_double.tscn']) {
	const target = path.join(directory, name);
	let text = fs.readFileSync(target, 'utf8').replace(/\r\n/g, '\n');
	if (!text.includes('[node name="Door1"')) continue;
	text = sections(text).filter(part => !/^\[sub_resource type="(SegmentShape2D|CapsuleShape2D)"/.test(part)
		&& !/^\[node name="(Door1|Door2|CollisionShape2D)"/.test(part)).join('\n');
	text = text.replace(/load_steps=\d+ /, '');
	if (name === 'door_double.tscn')
		text = text.replace('script = ExtResource("1_fcq6s")', 'script = ExtResource("1_fcq6s")\ndouble_leaf = true\nleaf_length = 14.0\nleaf_offset = Vector2(-27, 0)\nsecond_leaf_offset = Vector2(27, 0)\ninteraction_offset = Vector2(0, 0)\ninteraction_radius = 5.0\ninteraction_length = 24.0');
	fs.writeFileSync(target, text.replace(/\n{3,}/g, '\n\n').trimEnd() + '\n');
}
