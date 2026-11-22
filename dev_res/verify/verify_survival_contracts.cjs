const fs = require('fs');
const path = require('path');
const projectRoot = path.resolve(__dirname, '../..');
const read = file => fs.readFileSync(path.resolve(projectRoot, file), 'utf8');

function verifyDocuments(readDocument = read) {
  const results = [];
  function check(name, condition) {
    results.push({ name, passed: Boolean(condition) });
  }
  const current = readDocument('todo/docs/时间天气与体温.md');
  const design = readDocument('todo/08-体温昼夜天气.md');
  const contracts = readDocument('todo/00a-系统接口契约.md');
  const table = contracts.slice(contracts.indexOf('## 0.'), contracts.indexOf('## 1.'));
  const use = contracts.slice(contracts.indexOf('### 7.2'), contracts.indexOf('### 7.3'));
  check('heat_service_is_implemented', /热源.*已完成/.test(table));
  check('time_weather_services_are_implemented', /时间\/天气信号.*已完成/.test(table));
  check('consumption_has_one_existing_contract', /消费完成通知、食物感染、维生素 \/ 四环素已实现/.test(use) && !/占位|消费完成通知与特殊效果尚未实现/.test(use));
  check('vitamins_without_immunity_or_extra_settling', /不提供感染免疫/.test(current) && /分数时刻到期.*不插入状态结算或移动周期/.test(current));
  check('gas_island_has_no_shelter_or_warmth', /加油岛.*不供暖也不挡雨/.test(current));
  check('castle_warmth_is_three', /城堡、碉堡.*\| 3 \|/.test(current));
  check('authored_shared_indoor_geometry_and_foot_detector', /InteriorZone/.test(current) && /共享场景中的矩形形状资源和变换/.test(current) && /脚部 2×2 探测器与暖区矩形重叠/.test(current) && /门仅在其精灵范围与占用暖区相交时淡至 0\.25/.test(current) && /建筑区域只接收所属 `GameWorld` 的玩家探测器/.test(current) && !/heat_rects|探针与玩家身体使用相同胶囊/.test(current));
  check('next_weather_window_is_rerolled', /允许连续降水窗口/.test(current) && !/已有雨时必停/.test(current));
  check('hint_entry_and_complete_presentation', /两秒后开始/.test(current) && /总长 4\.2 秒/.test(current) && /每 0\.3 秒.*点击声/.test(current));
  check('complete_precipitation_cleanup', /地面效果每 0\.4 秒/.test(current) && /解绑、观察者释放或离树.*清叠层和地面效果/.test(current));
  for (const [name, doc] of [['implementation', current], ['design', design], ['interfaces', contracts]]) {
    check(name + '_intentional_day_rollover', /精确.*1440|1440.*精确/.test(doc));
    check(name + '_intentional_heatstroke_floor', /min\([^\n]*5\)/.test(doc));
    check(name + '_intentional_vitamin_replacement', /覆盖期限|覆盖为当前时刻/.test(doc));
    check(name + '_intentional_ambient_crossfade', /两秒交叉淡化|两秒环境音交叉淡化/.test(doc));
  }
  for (const [name, doc] of [['design', design], ['interfaces', contracts]]) {
    check(name + '_remaining_environment_interfaces', ['白昼', '换关', '正式照明', '生物时钟注入'].every(term => doc.includes(term)) && /禁(?:止降水|止起雨|雨)/.test(doc));
    const normalized = doc.replace(/\\/g, '/');
    const sourceReference = /回查\s+JSON(?:[\s。，；]|$)/i.test(normalized)
      || /回查[^。\n]*(?:^|[\s`])(?:\.\/)?(?:origin\/others\/文档\/datajs_export\/)?(?:event_sheets\/)?Game_events\.json(?:[`\s。，；]|$)/im.test(normalized);
    check(name + '_decoded_or_limitation', /OR/.test(doc) && sourceReference);
  }
  for (const [name, doc] of [['implementation', current], ['design', design]]) {
    check(name + '_night_vision_perk_integration', /(?:夜视天赋|夜视天赋同步)[^。\n]*(?:0\.9|为0\.9)/.test(doc) || /夜视天赋[^。\n]*已接入[^。\n]*0\.9/.test(doc));
    check(name + '_night_vision_entry', /set_night_strength/.test(doc));
    check(name + '_root_building_shared_geometry', /根节点下的 `InteriorZone` 与 `HeatSource` 共享[^。\n]*矩形形状资源和变换/.test(doc));
    check(name + '_world_scoped_building_sensors', /建筑区域只接收所属 `GameWorld` 的玩家探测器/.test(doc));
    check(name + '_occupied_room_door_fade', /门仅在其精灵范围与占用暖区相交时淡至 0\.25/.test(doc));
    check(name + '_registered_heat_sources', ['CAMPFIRE', 'INDOOR', 'VEHICLE', 'BUNKER', 'CabinHeat'].every(term => doc.includes(term)) && /篝火/.test(doc) && /帐篷/.test(doc));
    check(name + '_acid_public_infection_entry', /酸液[\s\S]{0,100}(?:`status\.infect\(\)`|`infect\(\)`)/.test(doc) || /`AcidExposure\.tick\(\)`[^。\n]*`status\.infect\(\)`/.test(doc));
    check(name + '_consumable_effect_resource', /NumberItemResource(?:\.consumable|`[\s\S]{0,20}`consumable)[^。\n]*ConsumableEffect/.test(doc));
    check(name + '_file_save_integration', /SaveSystem/.test(doc) && /to_dict\(\)/.test(doc) && /from_dict\(\)/.test(doc));
    check(name + '_bunker_environment_integration', /BunkerEnvironment/.test(doc) && /DaylightClock/.test(doc) && /(?:禁止降水|降水对玩家不生效)/.test(doc));
    check(name + '_no_obsolete_environment_claims', !/夜视天赋[^。\n]*(?:尚未实现|未接入)|夜视与换关玩法尚未接入|没有正式篝火|酸液直接设置感染标志|Inside[\\/]InteriorArea[\\/]HeatSource|heat_rects|独立热区角点|存档仅登记|当前只提供状态登记[^。\n]*未实现文件存取/.test(doc));
    check(name + '_no_obsolete_consumable_fields', !/NumberItemResource`? 保存 use_seconds|StatusItemResource`? 另存 infection_chance/.test(doc));
  }
  check('design_player_sensor_layer', /第 6 层 PLAYER_SENSOR[^。\n]*mask 第 5 层[^。\n]*monitorable true/.test(design) && !/HeatProbe[^。\n]*layer 0|HeatProbe[^。\n]*monitorable false/.test(design));

  const index = readDocument('todo/docs/README.md');
  const catalog = read('dev_res/verify/verify_gameplay.gd').match(/const GROUPS := \{([\s\S]*?)\}/)[1];
  const groups = [...catalog.matchAll(/"(\w+)":/g)].map(match => match[1]);
  const summary = index.match(/([^\s。\n]+)个玩法组共\s*(\d+)\s*例[：:]([^。\n]*)/);
  const counts = summary ? [...summary[3].matchAll(/`(\w+)`\s*(\d+)/g)] : [];
  const documented = new Map(counts.map(match => [match[1], Number(match[2])]));
  const chineseNumbers = ['零', '一', '二', '三', '四', '五', '六', '七', '八', '九'];
  const declaredGroups = summary && summary[1].replace(/[零一二三四五六七八九]/g, value => chineseNumbers.indexOf(value));
  const groupCount = declaredGroups && declaredGroups.includes('十')
    ? Number(declaredGroups.split('十')[0] || 1) * 10 + Number(declaredGroups.split('十')[1] || 0)
    : Number(declaredGroups);
  check('current_registered_groups', groupCount === groups.length && counts.length === groups.length && groups.every(group => documented.has(group)));
  check('current_case_total', Boolean(summary) && [...documented.values()].every(count => count > 0) && [...documented.values()].reduce((sum, count) => sum + count, 0) === Number(summary[2]));
  const survivalCount = design.match(/`survival` 当前 (\d+) 例/);
  check('current_survival_case_count', Boolean(survivalCount) && Number(survivalCount[1]) === documented.get('survival'));
  check('no_obsolete_case_totals', !/八个玩法组共\s*1083\s*例|合计\s*1110\s*例/.test(index));
  return results;
}

function regressionCases() {
  const designPath = 'todo/08-体温昼夜天气.md';
  const implementationPath = 'todo/docs/时间天气与体温.md';
  const indexPath = 'todo/docs/README.md';
  const cases = [{ name: 'current_documents', changes: {} }];
  for (const [label, file] of [['design', designPath], ['implementation', implementationPath]]) {
    for (const [name, statement] of [
      ['night_perk_unimplemented', '夜视天赋与夜视设备尚未实现。'],
      ['night_and_transition_unimplemented', '夜视与换关玩法尚未接入。'],
      ['legacy_heat_path', '建筑热源位于 Inside/InteriorArea/HeatSource。'],
      ['legacy_heat_path_windows', '建筑热源位于 Inside\\InteriorArea\\HeatSource。'],
      ['legacy_heat_geometry', '建筑热源使用 heat_rects。'],
      ['legacy_heat_corners', '建筑采用独立热区角点。'],
      ['formal_heat_unimplemented', '没有正式篝火、帐篷、车厢或地堡玩法。'],
      ['acid_direct_infection', '酸液直接设置感染标志。'],
      ['save_registration_only', '存档仅登记。'],
      ['file_save_unimplemented', '当前只提供状态登记，未实现文件存取。'],
    ]) {
      cases.push({ name: label + '_' + name, changes: { [file]: read(file) + '\n' + statement }, failure: label + '_no_obsolete_environment_claims' });
    }
    cases.push({ name: label + '_legacy_consumable_fields', changes: { [file]: read(file) + '\nNumberItemResource 保存 use_seconds，StatusItemResource 另存 infection_chance。' }, failure: label + '_no_obsolete_consumable_fields' });
    cases.push({ name: label + '_missing_night_entry', changes: { [file]: read(file).replaceAll('set_night_strength', 'set_overlay_strength') }, failure: label + '_night_vision_entry' });
    cases.push({ name: label + '_missing_heat_category', changes: { [file]: read(file).replaceAll('BUNKER', 'UNDERGROUND') }, failure: label + '_registered_heat_sources' });
    cases.push({ name: label + '_missing_file_save', changes: { [file]: read(file).replaceAll('SaveSystem', 'SaveFiles') }, failure: label + '_file_save_integration' });
    cases.push({ name: label + '_missing_bunker_clock', changes: { [file]: read(file).replaceAll('DaylightClock', 'LocalClock') }, failure: label + '_bunker_environment_integration' });
  }
  for (const [name, statement] of [
    ['legacy_sensor_layer', '玩家 HeatProbe：layer 0、mask 5。'],
    ['legacy_sensor_monitorable', '玩家 HeatProbe：monitorable false。'],
  ]) {
    cases.push({ name, changes: { [designPath]: read(designPath) + '\n' + statement }, failure: 'design_player_sensor_layer' });
  }
  const sourcePaths = ['Game_events.json', 'event_sheets/Game_events.json', 'origin/others/文档/datajs_export/event_sheets/Game_events.json', './origin/others/文档/datajs_export/event_sheets/Game_events.json', '.\\origin\\others\\文档\\datajs_export\\event_sheets\\Game_events.json', 'origin/others/文档/datajs_export/event_sheets/game_events.JSON'];
  for (const [index, sourcePath] of sourcePaths.entries()) {
    for (const file of [designPath, 'todo/00a-系统接口契约.md']) {
      const changed = read(file).replace(/回查[^。\n]*/, '回查 `' + sourcePath + '` 的事件块布尔标记');
      cases.push({ name: 'source_path_' + index + '_' + (file === designPath ? 'design' : 'interfaces'), changes: { [file]: changed } });
    }
  }
  for (const [label, file] of [['design', designPath], ['interfaces', 'todo/00a-系统接口契约.md']]) {
    for (const [name, sourcePath] of [['wrong_source_file', 'Unknown.json'], ['wrong_source_directory', 'unrelated/Game_events.json']]) {
      const changed = read(file).replace(/回查[^。\n]*/, '回查 `' + sourcePath + '` 的事件块布尔标记');
      cases.push({ name: label + '_' + name, changes: { [file]: changed }, failure: label + '_decoded_or_limitation' });
    }
  }
  cases.push({ name: 'missing_source_warning', changes: { [designPath]: read(designPath).replace(/资料使用限制：[^\n]*/, '') }, failure: 'design_decoded_or_limitation' });
  cases.push({ name: 'obsolete_group_total', changes: { [indexPath]: read(indexPath) + '\n八个玩法组共 1083 例，合计 1110 例。' }, failure: 'no_obsolete_case_totals' });
  cases.push({ name: 'incorrect_case_total', changes: { [indexPath]: read(indexPath).replace(/(个玩法组共\s*)(\d+)/, (_, prefix, count) => prefix + (Number(count) + 1)) }, failure: 'current_case_total' });
  cases.push({ name: 'missing_registered_group', changes: { [indexPath]: read(indexPath).replace(/`survival` (\d+)/, '`unknown` $1') }, failure: 'current_registered_groups' });
  cases.push({ name: 'incorrect_group_count', changes: { [indexPath]: read(indexPath).replace(/[^\s。\n]+个玩法组/, '零个玩法组') }, failure: 'current_registered_groups' });
  cases.push({ name: 'incorrect_survival_count', changes: { [designPath]: read(designPath).replace(/(`survival` 当前 )(\d+)/, (_, prefix, count) => prefix + (Number(count) + 1)) }, failure: 'current_survival_case_count' });
  return cases;
}

function runRegressionCases(verify = verifyDocuments) {
  let failed = 0;
  const cases = regressionCases();
  for (const entry of cases) {
    const results = verify(file => Object.hasOwn(entry.changes, file) ? entry.changes[file] : read(file));
    const passed = entry.failure
      ? results.some(result => result.name === entry.failure && !result.passed)
      : results.every(result => result.passed);
    if (!passed) failed++;
    console.log('CASE=' + entry.name + ' RESULT=' + (passed ? 'PASS' : 'FAIL'));
  }
  console.log('SURVIVAL_DOC_CASES=' + cases.length + ' FAILED=' + failed);
  return failed;
}

module.exports = { verifyDocuments, regressionCases, runRegressionCases };
if (require.main === module) {
  if (process.argv.includes('--self-test')) {
    process.exitCode = runRegressionCases() ? 1 : 0;
  } else {
    const results = verifyDocuments();
    const failures = results.filter(result => !result.passed);
    for (const result of failures) {
      console.log('FAIL ' + result.name);
    }
    console.log('CONTRACT_DOCS_CHECKS=' + results.length + ' ERRORS=' + failures.length);
    process.exitCode = failures.length ? 1 : 0;
  }
}
