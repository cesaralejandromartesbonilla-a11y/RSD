#==============================================================================
# Archivo: res://map_editor/road_structures.gd
# Descripcion: Punto de entrada UNICO para todo lo que la carretera hace con el terreno.
#
#   1) Muestrea la carretera y el terreno UNA vez (RoadTerrainSampler).
#   2) Clasifica los tramos UNA vez (RoadTerrainClassifier): los tramos no se solapan,
#      asi un mismo punto nunca es a la vez puente, tunel y trinchera.
#   3) Reparte cada tipo de tramo a su constructor.
#
# TODA la lectura del terreno ocurre en los pasos 1 y 2, ANTES de cualquier excavacion
# (excavar cambia el terreno y falsearia la deteccion).
#==============================================================================
class_name RoadStructures
extends RefCounted

const RoadTerrainSamplerScript = preload("res://map_editor/road_terrain_sampler.gd")
const RoadTerrainClassifierScript = preload("res://map_editor/road_terrain_classifier.gd")
const RoadBridgeBuilderScript = preload("res://map_editor/road_bridge_builder.gd")
const RoadTunnelBuilderScript = preload("res://map_editor/road_tunnel_builder.gd")
const RoadCutBuilderScript = preload("res://map_editor/road_cut_builder.gd")
const RoadRampGeneratorScript = preload("res://map_editor/road_ramp_generator.gd")


## Devuelve un resumen {fill, bridge, cut, tunnel} (numero de tramos) util para depurar.
static func attach_all(
	road_node: Node3D,
	curve: Curve3D,
	road_half_width: float,
	ground_height_fn: Callable,
	carve_fn: Callable = Callable(),
	other_curves: Array[Curve3D] = [],
	embankment_only: bool = false
) -> Dictionary:
	var summary := {"fill": 0, "bridge": 0, "cut": 0, "tunnel": 0}
	if not ground_height_fn.is_valid():
		return summary
	var hw: float = maxf(road_half_width + 1.25, 4.0)
	var smp := RoadTerrainSamplerScript.sample(curve, hw, ground_height_fn)
	if smp.pts.size() < 2:
		return summary
	var segs := RoadTerrainClassifierScript.classify(smp)
	var K := RoadTerrainClassifierScript.Kind

	var fills := RoadTerrainClassifierScript.of_kind(segs, K.FILL)
	var bridges := RoadTerrainClassifierScript.of_kind(segs, K.BRIDGE)
	if embankment_only:
		# Modo "Subida: Terraplen": todo hueco se rellena, no hay puentes
		fills.append_array(bridges)
		bridges = []
	var cuts := RoadTerrainClassifierScript.of_kind(segs, K.CUT)
	var tunnels := RoadTerrainClassifierScript.of_kind(segs, K.TUNNEL)
	summary["fill"] = fills.size()
	summary["bridge"] = bridges.size()
	summary["cut"] = cuts.size()
	summary["tunnel"] = tunnels.size()

	# Orden: primero lo que no excava, despues las trincheras y los tuneles
	RoadRampGeneratorScript.build_embankment_spans(road_node, smp, fills, road_half_width, ground_height_fn)
	RoadBridgeBuilderScript.build_bridge_spans(road_node, smp, bridges, road_half_width, ground_height_fn, other_curves)
	RoadCutBuilderScript.build_cut_spans(road_node, smp, cuts, road_half_width, ground_height_fn, carve_fn)
	RoadTunnelBuilderScript.build_tunnel_spans(road_node, smp, tunnels, road_half_width, carve_fn)
	return summary
