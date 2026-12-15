class_name TownSky
extends Node
## The sky and the light of the quarter round the clock (stage U17). It takes the working day that
## GarageLighting.daylight has set up (photographed sky, hard sun) and lets it pass: three
## photographed skies are cross-faded (shaders/env_sky_daynight.gdshader), the sun sinks towards the
## evening glow in the west and comes up out of the morning glow in the east, at night a high moon
## takes its place, and haze and glow follow. `look(hour)` says what the light is like at an hour;
## the node reads TownClock and sets it.
## Comparison pictures: Schedule I (dusk with the lamps already on, a navy night in which the street
## stays readable), Police Simulator: Patrol Officers (teal night sky, lighter at the horizon).

const SHADER := "res://shaders/env_sky_daynight.gdshader"
const DUSK_VIEW := "res://assets/sky/dusk_sky_view.jpg"
const DUSK_LIGHT := "res://assets/sky/dusk_sky_light.hdr"
const NIGHT_VIEW := "res://assets/sky/night_sky_view.jpg"
const NIGHT_LIGHT := "res://assets/sky/night_sky_light.hdr"
## Where the glow stands in the dusk picture and the moon in the night picture (share of the
## panorama's width from its left edge), and how high the moon stands there (degrees).
const DUSK_GLOW_U := 0.597
const MOON_U := 0.600
const MOON_UP := 60.8
## The sun by day: the one of GarageLighting.DAY_SUN (it stands in the south-west; south is +z,
## west is -x). In the evening it sinks to SUN_LOW degrees over the west, in the morning it comes
## up from there over the east.
const SUN_LOW := 4.0
const SUN_WEST_YAW := -80.0
const SUN_EAST_YAW := 70.0
const SUN_ENERGY := 3.0
const SUN_COLOR := Color("#fff4e2")
const SUN_LOW_COLOR := Color("#ff9a52")
## The moon: over the south-east, so that it lights the yard and the fronts across the street.
const MOON_YAW := 36.0
const MOON_ENERGY := 0.24
const MOON_COLOR := Color("#a9c2ff")
## The hours at which the light changes: the sun comes up from RISE on and is at its day's place at
## RISE_END; it leaves that place at SET and is down at SET_END. The sky goes from night to morning
## glow (DAWN .. RISE), on to the day (RISE .. DAY), from the day to the evening glow (EVENING ..
## SET_END) and on to the night (SET_END .. NIGHT).
const DAWN := 5.0
const RISE := 6.0
const DAY := 7.5
const RISE_END := 9.0
const SET := 16.5
const EVENING := 18.0
const SET_END := 19.5
const NIGHT := 21.0
## Distance haze by day (as GarageLighting.daylight sets it), in the glow and at night.
const HAZE_DAY := Color("#b4c8de")
const HAZE_DUSK := Color("#8f7f96")
const HAZE_NIGHT := Color("#0a1019")

## How far the clock moves before the light is set anew (hours): a tenth of a game minute, on the
## low grade two game minutes (there the sky's light is filtered in steps, spread over frames).
const STEP := 1.0 / 600.0
const STEP_LOW := 1.0 / 30.0

var _env: Environment
var _sun: DirectionalLight3D
var _sky: ShaderMaterial
var _shown := -1.0
var _step := STEP
## What the sky's material was last told, by parameter (see `_tell`).
var _told := {}


## Sets the sky of `level` (lit by GarageLighting.build and .daylight) going round the clock.
static func build(level: Node3D) -> TownSky:
	var sky := TownSky.new()
	sky.name = "TownSky"
	level.add_child(sky)
	return sky


## How dark it is at `hour`: 0 by day, 1 at night, in between while the light goes or comes. Lamps,
## windows and headlights are on from LIT up.
const LIT := 0.3
static func dark(hour: float) -> float:
	if hour < 12.0:
		return 1.0 - smoothstep(DAWN, DAY, hour)
	return smoothstep(EVENING, NIGHT, hour)


## Whether lamps, lit windows and headlights are on at `hour`.
static func lamps_on(hour: float) -> bool:
	return dark(hour) >= LIT


## What the light is like at `hour` (0 up to 24):
##   day, dusk, night: how much of each sky shows (they add up to 1)
##   day_turn, dusk_turn, night_turn: the panoramas turned so that sun, glow and moon stand where
##     the light comes from (full turns)
##   sun_yaw, sun_pitch (degrees, as DirectionalLight3D.rotation_degrees), sun_energy, sun_color,
##     moon: whether that light is the moon
##   haze: the colour of the distance haze
static func look(hour: float) -> Dictionary:
	var day := 0.0
	var dusk := 0.0
	var night := 0.0
	if hour < DAWN or hour >= NIGHT:
		night = 1.0
	elif hour < RISE:
		dusk = smoothstep(DAWN, RISE, hour)
		night = 1.0 - dusk
	elif hour < DAY:
		day = smoothstep(RISE, DAY, hour)
		dusk = 1.0 - day
	elif hour < EVENING:
		day = 1.0
	elif hour < SET_END:
		dusk = smoothstep(EVENING, SET_END, hour)
		day = 1.0 - dusk
	else:
		night = smoothstep(SET_END, NIGHT, hour)
		dusk = 1.0 - night
	var day_yaw: float = GarageLighting.DAY_SUN.y
	var day_up: float = -GarageLighting.DAY_SUN.x
	var morning := hour < 12.0
	# The sun: how far it is on its way between the horizon (0) and its day's place (1).
	var up := smoothstep(RISE, RISE_END, hour) if morning else 1.0 - smoothstep(SET, SET_END, hour)
	var sun_yaw := lerpf(SUN_EAST_YAW if morning else SUN_WEST_YAW, day_yaw, up)
	var sun_up := lerpf(SUN_LOW, day_up, up)
	# A low sun is weak and red; below a third of its way up it fades out altogether.
	var sun_energy := SUN_ENERGY * smoothstep(0.0, 0.35, up) * lerpf(0.55, 1.0, up)
	var out := {
		day = day, dusk = dusk, night = night,
		day_turn = (sun_yaw - day_yaw) / 360.0,
		dusk_turn = DUSK_GLOW_U - _u(SUN_EAST_YAW if morning else SUN_WEST_YAW),
		night_turn = MOON_U - _u(MOON_YAW),
		sun_yaw = sun_yaw, sun_pitch = -sun_up, sun_energy = sun_energy,
		sun_color = SUN_LOW_COLOR.lerp(SUN_COLOR, smoothstep(0.1, 0.7, up)), moon = false,
		haze = Color(HAZE_DAY.r * day + HAZE_DUSK.r * dusk + HAZE_NIGHT.r * night,
			HAZE_DAY.g * day + HAZE_DUSK.g * dusk + HAZE_NIGHT.g * night,
			HAZE_DAY.b * day + HAZE_DUSK.b * dusk + HAZE_NIGHT.b * night),
	}
	# The moon takes over once the sun is down (the one light is turned while it is dark).
	if up <= 0.0:
		var moon := smoothstep(SET_END + 0.25, NIGHT, hour) if not morning else 1.0 - smoothstep(DAWN - 0.5, RISE - 0.25, hour)
		out.moon = true
		out.sun_yaw = MOON_YAW
		out.sun_pitch = -MOON_UP
		out.sun_energy = MOON_ENERGY * moon
		out.sun_color = MOON_COLOR
	return out


## Where in a panorama (share of its width) the direction stands from which a light with the yaw
## `yaw` (degrees) shines. The engine reads a sky panorama at atan2(x, -z) of the direction looked
## in (north, -z, is its left edge; east a quarter in); a light with that yaw comes from
## (sin yaw, cos yaw).
static func _u(yaw: float) -> float:
	return fposmod(0.5 - yaw / 360.0, 1.0)


func _ready() -> void:
	# (Headless nothing is drawn: tests ask `look` and `dark` themselves.)
	if not StationKit.visual():
		set_process(false)
		return
	var level := get_parent()
	var we := level.get_node_or_null(^"WorldEnvironment") as WorldEnvironment
	_sun = level.get_node_or_null(^"Sun") as DirectionalLight3D
	if we == null or we.environment == null or we.environment.sky == null or _sun == null:
		set_process(false)
		return
	_env = we.environment
	var day_sky := _env.sky.sky_material as ShaderMaterial
	_sky = ShaderMaterial.new()
	_sky.shader = load(SHADER)
	_sky.set_shader_parameter(&"day_view", day_sky.get_shader_parameter(&"view_panorama") if day_sky else load(GarageLighting.DAY_SKY_VIEW))
	_sky.set_shader_parameter(&"day_light", day_sky.get_shader_parameter(&"light_panorama") if day_sky else load(GarageLighting.DAY_SKY_LIGHT))
	_sky.set_shader_parameter(&"dusk_view", load(DUSK_VIEW))
	_sky.set_shader_parameter(&"dusk_light", load(DUSK_LIGHT))
	_sky.set_shader_parameter(&"night_view", load(NIGHT_VIEW))
	_sky.set_shader_parameter(&"night_light", load(NIGHT_LIGHT))
	# A sky that changes is filtered anew while it does: with the quick filter (which needs this
	# size) on every frame, on the low grade in coarse steps, each spread over a few frames.
	if EnvQuality.is_low():
		_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		_step = STEP_LOW
	else:
		_env.sky.radiance_size = Sky.RADIANCE_SIZE_256
		_env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	_env.sky.sky_material = _sky
	_apply(TownClock.hour_of(get_tree()))


func _process(_delta: float) -> void:
	var hour := TownClock.hour_of(get_tree())
	if absf(hour - _shown) > _step:
		_apply(hour)


func _apply(hour: float) -> void:
	_shown = hour
	var now := look(hour)
	for key: String in ["day", "dusk", "night"]:
		_tell(StringName(key + "_weight"), now[key])
		_tell(StringName(key + "_turn"), now[key + "_turn"])
	_sun.rotation_degrees = Vector3(now.sun_pitch, now.sun_yaw, 0.0)
	_sun.light_energy = now.sun_energy
	_sun.light_color = now.sun_color
	_sun.visible = float(now.sun_energy) > 0.001
	# The moon's shadows are soft; the sun's are those of GarageLighting.daylight. (On the low
	# grade both stay hard: a light with a width costs a search for every lit pixel.)
	_sun.light_angular_distance = 0.0 if EnvQuality.is_low() else (1.6 if now.moon else 0.55)
	_env.fog_light_color = now.haze
	var night: float = now.night
	_env.glow_intensity = lerpf(0.5, 0.85, night)
	_env.glow_hdr_threshold = lerpf(1.6, 1.15, night)


## Tells the sky's material `value` for `param`, if that is news to it: every word to the material
## has the sky's light drawn and filtered anew, and for most of the day and of the night the sky
## stands still.
func _tell(param: StringName, value: float) -> void:
	if _told.get(param) == value:
		return
	_told[param] = value
	_sky.set_shader_parameter(param, value)
