extends RefCounted
## Hysteretic visual-only distance controller. Samples once per wall-clock
## second, never changes physics residency, simulation, or renderer API.
const MIN_RADIUS:=3
const MAX_RADIUS:=5
const SAMPLE_MS:=1000
const DOWN_SAMPLES:=3
const UP_SAMPLES:=8
const COOLDOWN_MS:=8000
var radius:=MAX_RADIUS
var target_fps:=30
var low:=0
var high:=0
var last_sample:=-1
var last_change:=-1
var changes:=0

func configure(target: int,initial: int=MAX_RADIUS) -> void:
	target_fps=clampi(target,30,120)
	radius=clampi(initial,MIN_RADIUS,MAX_RADIUS)
	changes=0
	reset_window()

func reset_window() -> void:
	low=0
	high=0
	last_sample=-1
	last_change=-1

func sample(now: int,fps: float,eligible: bool) -> bool:
	if not eligible or not is_finite(fps) or fps<=0.0:
		reset_window()
		return false
	if last_sample<0:
		last_sample=now
		last_change=now
		return false
	if now<last_sample or now-last_sample>3000:
		reset_window()
		last_sample=now
		last_change=now
		return false
	if now-last_sample<SAMPLE_MS: return false
	last_sample=now
	if fps<float(target_fps)*0.85:
		low+=1
		high=0
	elif fps>=float(target_fps)*0.98:
		high+=1
		low=0
	else:
		low=0
		high=0
	if now-last_change<COOLDOWN_MS: return false
	var next:=radius
	if low>=DOWN_SAMPLES: next=maxi(MIN_RADIUS,radius-1)
	elif high>=UP_SAMPLES: next=mini(MAX_RADIUS,radius+1)
	if next==radius: return false
	radius=next
	changes+=1
	last_change=now
	low=0
	high=0
	return true
