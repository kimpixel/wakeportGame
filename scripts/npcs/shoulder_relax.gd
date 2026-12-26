class_name ShoulderRelax
extends SkeletonModifier3D
## Nach der Animation einer ClipFigure:
##  * Schlüsselbeine absenken und Oberarme etwas an den Körper holen – die Meshy-Clips halten die Schultern
##    zu hoch, die Figur wirkte dadurch steif (Drehung im Skelett-Raum quer zur Knochenrichtung, Spitze nach unten).
##  * rechte Hand per IK (HumanRig.arm) oben ans Brett, das neben ihm steht – sonst würde es umfallen.
##    Der linke Arm bleibt frei für die Clips (Winken, Jubel, Reden …).

static var CLAVICLE_DOWN := 0.30     # rad, Schlüsselbein nach unten
static var ARM_IN := 0.12            # rad, Oberarm zum Körper

var figure: Node3D                   # die ClipFigure (Bezug für hold_hand/hold_pole)
var hold_hand := Vector3.ZERO        # Ziel der rechten Hand (lokal zur Figur), ZERO = nichts halten
var hold_pole := Vector3.ZERO        # Ellbogen zeigt dorthin (lokal zur Figur)

var _bones := {}                     # Seite -> [clavicle, upperarm, lowerarm]
var _rig: HumanRig


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for s in ["l", "r"]:
		var ids := [sk.find_bone("clavicle_" + s), sk.find_bone("upperarm_" + s), sk.find_bone("lowerarm_" + s)]
		if not ids.has(-1):
			_bones[s] = ids
	if hold_hand != Vector3.ZERO and sk.find_bone("hand_r") >= 0:
		_rig = HumanRig.new(sk)


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for s: String in _bones:
		var ids: Array = _bones[s]
		_lower(sk, ids[0], ids[1], CLAVICLE_DOWN)
		_lower(sk, ids[1], ids[2], ARM_IN)
	if _rig and figure:
		var xf := figure.global_transform
		_rig.arm("r", _rig.to_skel(xf * hold_hand), _rig.to_skel(xf * hold_pole))


## Knochen `bone` so drehen, dass die Richtung zu `child` um `ang` nach unten kippt.
func _lower(sk: Skeleton3D, bone: int, child: int, ang: float) -> void:
	var g := sk.get_bone_global_pose(bone)
	var dir := sk.get_bone_global_pose(child).origin - g.origin
	var axis := dir.cross(Vector3.DOWN)
	if axis.length() < 1e-4:
		return
	var nb := Basis(axis.normalized(), ang) * g.basis
	var parent := sk.get_bone_parent(bone)
	var pb := sk.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	sk.set_bone_pose_rotation(bone, Quaternion((pb.inverse() * nb).orthonormalized()))
