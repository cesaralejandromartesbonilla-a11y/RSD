#==============================================================================
# Archivo: res://map_editor/road_terrain_classifier.gd
# Descripcion: Decide QUE estructura va en cada tramo de la carretera a partir de las
#              muestras de RoadTerrainSampler. Es una funcion pura (mismas muestras ->
#              mismos tramos) y los tramos NO se solapan.
#
#   GRADE   carretera a nivel del terreno (no hace falta nada)
#   FILL    terraplen: carretera algo elevada, hueco corto o poco profundo
#   BRIDGE  puente: hueco profundo o largo; el TIPO depende de longitud Y profundidad
#   CUT     trinchera abierta con muros de contencion: carretera bajo el terreno pero
#           SIN suficiente terreno encima para un tunel (p. ej. una planicie)
#   TUNNEL  tunel: solo donde hay un cerro de verdad encima (cobertura minima)
#==============================================================================
class_name RoadTerrainClassifier
extends RefCounted

const RoadTerrainSamplerScript = preload("res://map_editor/road_terrain_sampler.gd")

enum Kind { GRADE = 0, FILL = 1, BRIDGE = 2, CUT = 3, TUNNEL = 4 }
# Misma numeracion que RoadBridgeBuilder.BridgeType
enum BridgeKind { BEAM = 0, TRUSS = 1, ARCH = 2, SUSPENSION = 3 }

# --- puentes / terraplenes (altura libre media sobre el terreno)
const ABOVE_ENTER_M: float = 2.0
const ABOVE_LEAVE_M: float = 1.2
const FILL_MAX_HEIGHT_M: float = 5.0     # hasta esta altura un hueco se RELLENA...
const FILL_MAX_LEN_M: float = 120.0      # ...si ademas no es muy largo
# --- puente colgante: solo valles hondos, largos y casi rectos
const SUSPENSION_MIN_LEN_M: float = 180.0
const SUSPENSION_MIN_DEPTH_M: float = 25.0
const SUSPENSION_MAX_TURN_DEG: float = 25.0
const ARCH_MAX_TURN_DEG: float = 60.0
# --- trincheras y tuneles (enterramiento)
const BELOW_ENTER_M: float = 0.6
const BELOW_LEAVE_M: float = 0.3
const TUNNEL_HEIGHT_M: float = 5.2
const TUNNEL_WALL_M: float = 0.55
const TUNNEL_MIN_COVER_M: float = 1.5    # terreno minimo sobre la clave del tunel
const TUNNEL_COVER_M: float = TUNNEL_HEIGHT_M + TUNNEL_WALL_M + TUNNEL_MIN_COVER_M   # 7.25 m
const TUNNEL_MIN_LEN_M: float = 20.0


class Segment:
	var kind: int = Kind.GRADE
	var i0: int = 0                # primera muestra (inclusive)
	var i1: int = 0                # ultima muestra (inclusive)
	var depth: float = 0.0         # BRIDGE/FILL: altura libre maxima; CUT/TUNNEL: enterramiento maximo
	var length: float = 0.0
	var bridge_type: int = 0       # solo BRIDGE
	var turn_deg: float = 0.0      # giro total del tramo (grados), solo BRIDGE


## Tipo de puente segun longitud, profundidad Y rectitud del tramo.
## El colgante necesita un valle hondo, largo y casi recto: en una curva o en una distancia
## corta los cables no tienen sentido (antes bastaba con 115 m de largo y 18 m de hondo).
static func bridge_type_for(length: float, depth: float, turn_deg: float = 0.0) -> int:
	if length < 36.0 or depth < 8.0:
		return BridgeKind.BEAM
	if length < 72.0:
		return BridgeKind.TRUSS
	if length >= SUSPENSION_MIN_LEN_M and depth >= SUSPENSION_MIN_DEPTH_M and turn_deg <= SUSPENSION_MAX_TURN_DEG:
		return BridgeKind.SUSPENSION
	if length < SUSPENSION_MIN_LEN_M and depth >= 12.0 and turn_deg <= ARCH_MAX_TURN_DEG:
		return BridgeKind.ARCH
	return BridgeKind.TRUSS


## Giro total (grados) entre las muestras i0..i1, a partir de los laterales.
static func turning_deg(smp, i0: int, i1: int) -> float:
	var total := 0.0
	for i in range(i0, i1):
		total += acos(clampf(smp.rights[i].dot(smp.rights[i + 1]), -1.0, 1.0))
	return rad_to_deg(total)


static func classify(smp) -> Array[Segment]:
	var out: Array[Segment] = []
	var n: int = smp.pts.size()
	if n < 2:
		return out
	var dists: PackedFloat32Array = smp.dists

	# ---------- carretera POR ENCIMA del terreno: terraplen o puente
	for sp in RoadTerrainSamplerScript.find_spans(smp.clear_avg, dists, ABOVE_ENTER_M, ABOVE_LEAVE_M, 6.0, 14.0):
		var seg := Segment.new()
		seg.i0 = maxi(0, sp.x - 1)           # incluye los estribos (un paso a cada lado)
		seg.i1 = mini(n - 1, sp.y + 1)
		seg.length = dists[seg.i1] - dists[seg.i0]
		for i in range(seg.i0, seg.i1 + 1):
			seg.depth = maxf(seg.depth, smp.clear_avg[i])
		if seg.depth < FILL_MAX_HEIGHT_M and seg.length <= FILL_MAX_LEN_M:
			seg.kind = Kind.FILL
		else:
			seg.kind = Kind.BRIDGE
			seg.turn_deg = turning_deg(smp, seg.i0, seg.i1)
			seg.bridge_type = bridge_type_for(seg.length, seg.depth, seg.turn_deg)
		out.append(seg)

	# ---------- carretera POR DEBAJO del terreno: trinchera o tunel
	var bury := PackedFloat32Array()
	for v in smp.clear_avg:
		bury.append(-v)
	var below: Array[Vector2i] = RoadTerrainSamplerScript.find_spans(bury, dists, BELOW_ENTER_M, BELOW_LEAVE_M, 8.0, 12.0)
	# Nucleos de tunel: cobertura suficiente en TODO el abanico lateral (un cerro, no una zanja)
	var cores: Array[Vector2i] = RoadTerrainSamplerScript.find_spans(
		smp.bury_fan, dists, TUNNEL_COVER_M, TUNNEL_COVER_M * 0.8, TUNNEL_MIN_LEN_M, 24.0)
	for sp in below:
		var cursor := sp.x
		for core in cores:
			if core.y < sp.x or core.x > sp.y:
				continue
			var c0 := maxi(core.x, sp.x)
			var c1 := mini(core.y, sp.y)
			if c0 - cursor >= 1:
				out.append(_make_dug(smp, Kind.CUT, cursor, c0))
			out.append(_make_dug(smp, Kind.TUNNEL, c0, c1))
			cursor = c1
		if sp.y - cursor >= 1:
			out.append(_make_dug(smp, Kind.CUT, cursor, sp.y))

	out.sort_custom(func(a: Segment, b: Segment) -> bool: return a.i0 < b.i0)
	return out


static func _make_dug(smp, kind: int, i0: int, i1: int) -> Segment:
	var seg := Segment.new()
	seg.kind = kind
	seg.i0 = i0
	seg.i1 = i1
	seg.length = smp.dists[i1] - smp.dists[i0]
	for i in range(i0, i1 + 1):
		seg.depth = maxf(seg.depth, -smp.clear_avg[i])
	return seg


static func of_kind(segs: Array[Segment], kind: int) -> Array[Segment]:
	var out: Array[Segment] = []
	for s in segs:
		if s.kind == kind:
			out.append(s)
	return out
