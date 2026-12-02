extends RefCounted
## Thirty distinct item stacks. No gameplay stack-size limit.
const SLOTS:=30
const MAX_EXACT:=9007199254740991 # JSON integer precision.
static func valid_item(id:Variant)->bool:
	return id is String and not id.is_empty() and id.length()<=64 and id not in ["training_blade","coins","copper","silver","gold","gems"]
static func valid_count(value:Variant)->bool:
	return (value is int or value is float) and is_finite(float(value)) and value>0 and value<=MAX_EXACT and float(value)==floorf(float(value))
static func decode(raw:Variant)->Dictionary:
	if not raw is Dictionary or raw.size()>SLOTS: return {"ok":false}
	var result:Dictionary={}
	for id in raw:
		if not valid_item(id) or not valid_count(raw[id]): return {"ok":false}
		result[id]=int(raw[id])
	return {"ok":true,"items":result}
static func deposit(bag:Dictionary,chest:Dictionary,id:String,amount:int)->int:
	if not valid_item(id) or amount<=0 or not bag.has(id): return 0
	if not chest.has(id) and chest.size()>=SLOTS: return 0
	var count:int=mini(amount,mini(int(bag.get(id,0)),MAX_EXACT-int(chest.get(id,0))))
	if count<=0: return 0
	bag[id]=int(bag[id])-count
	chest[id]=int(chest.get(id,0))+count
	return count
static func withdraw(bag:Dictionary,chest:Dictionary,id:String,amount:int,fitting:int)->int:
	if not valid_item(id) or amount<=0 or fitting<=0: return 0
	var count:int=mini(mini(amount,fitting),int(chest.get(id,0)))
	if count<=0: return 0
	bag[id]=int(bag.get(id,0))+count
	chest[id]=int(chest[id])-count
	if int(chest[id])==0: chest.erase(id)
	return count
