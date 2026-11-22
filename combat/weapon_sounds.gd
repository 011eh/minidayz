class_name WeaponSounds
extends RefCounted

## Fire sounds keyed by the weapon resource's item name; files come from asset/media/weapon.

const FIRE := {
	&"Improvised Bow": "bow_1", &"Crossbow": "bow_1",
	&"AK-74": "ak74_1", &"AKM": "akm_1", &"AKS74U": "ak74_3", &"AUG": "steyraug_shot_0",
	&"Bizon": "bizon_shot_1", &"IZH-43": "izh_1", &"FN CAL": "fn_fal_single_1", &"Groza": "groza_shot_1",
	&"L85": "l85", &"M4 Carbine": "m4_single_1", &"Madsen": "madsen_shot", &"Mosin": "mosin_1",
	&"MP5K": "mp5k_single_0", &"Remington 870": "remington_1", &"Repeater": "repeater", &"RPK": "akm_3",
	&"Saiga-12": "saiga12", &"SKS": "sks_close_0", &"Sporter 22": "sporter_22", &"SV-98": "sv98_shot_1",
	&"SVD": "svd_single_0", &"UMP-45": "ump45_single_1", &"VSS": "vss_shot_3",
	&"Amphibia": "amph_1", &"Kolt 1911": "colt_1", &"FNX-45": "fnx_1", &"Glock": "glock19_single_1",
	&"MAC-10": "mac10_1", &"Magnum": "magnum_single_1", &"PB": "pb_shot_1", &"PM": "pm_shot",
	&"Rare Kolt 1911": "colt_2", &"Sawed IZH-43": "izh_2", &"Sawed Repeater": "repeater", &"Sawed Mosin": "mosin_2",
}
const SWING := ["res://asset/media/action/punch_swipes_0.ogg", "res://asset/media/action/punch_swipes_1.ogg"]
const BODY_HIT := ["res://asset/media/effect/body_1.ogg", "res://asset/media/effect/body_2.ogg"]
const EMPTY_CLICK := "res://asset/media/effect/empty_click.ogg"
const RELOAD_START := "res://asset/media/action/reload_pistol.ogg"
const RELOAD_END := "res://asset/media/action/reload_rifle.ogg"
const BOW_RELOAD := "res://asset/media/weapon/bow_reload.ogg"

static func fire_path(weapon_name: StringName) -> String:
	return "res://asset/media/weapon/%s.ogg" % FIRE[weapon_name] if FIRE.has(weapon_name) else ""
