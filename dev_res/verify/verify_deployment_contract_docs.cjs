const fs = require('fs');
const path = require('path');
const args = process.argv.slice(2);
if (args.length && (args.length !== 2 || args[0] !== '--documents-root')) {
  throw new Error('Usage: node verify_deployment_contract_docs.cjs [--documents-root directory]');
}
const documentsRoot = args.length ? path.resolve(args[1]) : path.resolve(__dirname, '../..');
const read = file => fs.readFileSync(path.join(documentsRoot, file), 'utf8');
let checks = 0;
let errors = 0;
function check(name, condition) {
  checks++;
  if (!condition) { errors++; console.log('FAIL ' + name); }
}
const combat = read('todo/docs/战斗.md');
const creatures = read('todo/docs/生物.md');
const perks = read('todo/docs/经验与天赋.md');
const deployment = read('todo/docs/建造部署与种植.md');
const design = read('todo/10-建造部署与种植.md');
function footShoreAllowed(doc) {
  const clauses = (doc.match(/AT_FEET[^。；;\n]*/g) || [])
    .filter(clause => clause.includes('篝火') && clause.includes('捕兽夹'));
  return clauses.length > 0 && clauses.every(clause =>
    /可在可站立沙岸(?:部署|放置)/.test(clause)
    && !/禁止|拒绝|不(?:可|能)|PREVIEW/.test(clause));
}
function section(doc, heading) {
  const lines = doc.replace(/`/g, '').split(/\r?\n/);
  const start = lines.findIndex(line => line === heading);
  if (start < 0) return '';
  const end = lines.findIndex((line, index) => index > start && line.startsWith('## '));
  return lines.slice(start + 1, end < 0 ? lines.length : end).join('\n');
}
function campfireContracts(doc) {
  const text = section(doc, '## 篝火场景与点燃');
  return {
    saved_state_and_file_chain: ['charges', 'burn_remaining', 'RuntimeObjects', 'campfire', '可信工厂', 'GameWorld', 'SaveSystem'].every(term => text.includes(term))
      && !/(?:未实现|没有|尚未接入)文件存取|只提供状态登记/.test(text),
    stable_target_and_material_resolution: ['WorldActions.capture', 'runtime/', 'WorldActions.resolve', 'target_for', 'resolve_item_source', 'sources.item', 'CampfireProvider.restore_action'].every(term => text.includes(term))
      && !/(?:resolver|解析器)[^。\n]*尚不支持|聚合方须扩展[^。\n]*解析/.test(text),
    restore_order_and_callbacks: /先恢复世界服务、运行对象和地面来源[^。]*Player\.from_dict[^。]*完成\/取消回调/.test(text),
    continuation_without_prepayment_or_sound_replay: /恢复不扣火柴、不重播起始音[^。]*完成时复用原成本和点火事务/.test(text),
  };
}
function shrapnelContracts(doc, heading) {
  const text = section(doc, heading);
  return {
    registered_runtime_factory: ['RuntimeObjects', 'shrapnel', '可信工厂', '保存及重建'].every(term => text.includes(term))
      && !/(?:弹片|ShrapnelBurst)[^。\n]*(?:不进入|不进|不纳入|不保存|不支持保存|不支持存档|不参与保存)/.test(doc),
    complete_saved_scheduler: ['batches', 'next_batch', 'interval', 'remaining', 'rng_seed/rng_state', 'traces', 'cleanup_remaining'].every(term => text.includes(term)),
    unfired_batches_continue_without_replay: /尚未结算的批次/.test(text) && /已经结算的伤害和爆炸音不重播/.test(text),
    snapshot_gate: ['ShrapnelBurst.can_save()', '完整配置', '不在批次结算或通知中', 'RuntimeObjects', 'can_save() 为 false', '拒绝本次快照'].every(term => text.includes(term)),
  };
}
check('combat_shrapnel_random_damage', !combat.includes('其它目标用75、TRAP') && /狼保留小数/.test(combat) && /NPC.*取整/.test(combat));
check('creature_shrapnel_random_damage', !creatures.includes('take_damage 接收75、TRAP来源') && /弹片.*75.*±25%.*狼保留小数/.test(creatures));
check('agronomy_implemented_separately_from_future_perks', !perks.includes('spotter` / `agronom` / `trunkster') && /agronom[^\n]*已接入[^\n]*枯萎/.test(perks));
for (const [name, doc] of [['deployment', deployment], ['design', design]]) {
  check(name + '_trigger_notification_is_first_batch_commit', ['触发提交', '首批', '后两批尚未结算'].every(term => doc.includes(term)));
  check(name + '_shore_foot_placement_allowed', footShoreAllowed(doc));
  for (const [mutation, replacement] of [
    ['sand_forbidden', '禁止在沙地部署'],
    ['shore_forbidden', '禁止在沙岸部署'],
    ['shore_not_allowed', '不可在可站立沙岸部署'],
    ['permission_missing', '沙岸部署规则未说明'],
    ['preview_permission_only', '禁止在沙地部署；PREVIEW 可在可站立沙岸部署'],
    ['conflicting_permission', '可在可站立沙岸部署但禁止在沙地部署'],
  ]) {
    const changed = doc.replace(/可在可站立沙岸(?:部署|放置)/, replacement);
    check(name + '_rejects_' + mutation, changed !== doc && !footShoreAllowed(changed));
  }
}
check('combat_shared_projectile_path_and_player_offset', combat.includes('ProjectileHit') && combat.includes('target: Node = null') && /仅.*Player.*damage_offset/.test(combat));
check('campfire_retained_reentry_contract', /request_ready[^\n]*重入[^\n]*热[^\n]*音/.test(deployment));
const catalogSection = section(deployment, '## 部署目录与入口');
check('barbed_wire_file_chain_and_transient_slow_boundary', ['RuntimeObjects', 'barbed_wire_h', 'barbed_wire_v', '可信工厂', 'GameWorld', 'SaveSystem', '临时减速未进入保存记录'].every(term => catalogSection.includes(term))
  && !/没有文件存取/.test(catalogSection));
for (const [name, valid] of Object.entries(campfireContracts(deployment))) {
  check('campfire_' + name, valid);
}
for (const [name, doc, heading] of [
  ['deployment', deployment, '## 陷阱与弹片'],
  ['design', design, '## 6. 持久状态与后续接口'],
]) {
  for (const [contract, valid] of Object.entries(shrapnelContracts(doc, heading))) {
    check(name + '_shrapnel_' + contract, valid);
  }
}
for (const [name, original, replacement] of [
  ['file_chain_denied', 'SaveSystem 写入及读取完整槽文件', '当前只提供状态登记，未实现文件存取'],
  ['dispatcher_missing', 'WorldActions.resolve', 'UnknownActions.resolve'],
  ['stable_target_missing', 'runtime/', 'unstable/'],
  ['material_resolver_missing', 'resolve_item_source', 'unknown_item_source'],
  ['provider_restore_missing', 'CampfireProvider.restore_action', 'CampfireProvider.execute'],
  ['restore_window_missing', 'Player.from_dict', 'Player.to_dict'],
  ['premature_cost', '恢复不扣火柴', '恢复扣除火柴'],
  ['sound_replayed', '不重播起始音', '重播起始音'],
]) {
  const changed = deployment.replaceAll(original, replacement);
  check('campfire_rejects_' + name, changed !== deployment && Object.values(campfireContracts(changed)).includes(false));
}
for (const [name, doc, heading] of [
  ['deployment', deployment, '## 陷阱与弹片'],
  ['design', design, '## 6. 持久状态与后续接口'],
]) {
  for (const [mutation, original, replacement] of [
    ['factory_missing', 'shrapnel', 'unknown_factory'],
    ['next_batch_missing', 'next_batch', 'unknown_index'],
    ['random_state_missing', 'rng_seed/rng_state', 'unknown_random'],
    ['traces_missing', 'traces', 'unknown_lines'],
    ['cleanup_missing', 'cleanup_remaining', 'unknown_cleanup'],
    ['damage_replayed', '已经结算的伤害和爆炸音不重播', '已经结算的伤害和爆炸音重播'],
    ['busy_snapshot_allowed', 'can_save() 为 false 会拒绝本次快照', 'can_save() 为 false 允许本次快照'],
  ]) {
    const changed = doc.replaceAll(original, replacement);
    check(name + '_shrapnel_rejects_' + mutation, changed !== doc && Object.values(shrapnelContracts(changed, heading)).includes(false));
  }
}
console.log('DEPLOYMENT_DOC_CONTRACTS checks=' + checks + ' errors=' + errors);
process.exitCode = errors ? 1 : 0;
