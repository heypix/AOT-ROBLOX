-- Figurants locaux. Aucune collision, cible de combat ou prise de grappin.
local People={}
local V,F,A=Vector3.new,CFrame.new,CFrame.Angles
local sin,cos,pi=math.sin,math.cos,math.pi
local mat=Enum.Material
local jackets={officier="224544",veilleur="31585A",soigneur="DED4BD",guetteur="45613E",garde="495667",civil="864E3F",marchand="594434",docker="687889"}
local colors={"D8A077","E9BB90","B77E58","E2B183","A26748"}
local hairs={"412D25","653F2A","352723","895237","2C2628"}
local function part(parent,name,cf,size,color,material)
	local a=Instance.new("Part")
	a.Name=name
	a.Anchored=true
	a.CanCollide=false
	a.CanTouch=false
	a.CanQuery=false
	a.CastShadow=size.Magnitude>1.3
	a.Color=Color3.fromHex(color)
	a.Material=material or mat.SmoothPlastic
	a.Size=size
	a.CFrame=cf
	a.Parent=parent
	return a
end
local function actor(parent,route,i)
	local role=route.role
	local leader=i==0
	local model=Instance.new("Model")
	model.Name=role.."_"..i
	local rig={}
	local cast=tonumber(route.cast)
	local skin=colors[cast and ((cast-1)%5+1) or (i+2)%5+1]
	local hair=cast==1 and "63594B" or hairs[cast and (cast%5+1) or (i+2)%5+1]
	local cloth=jackets[role]
	local dark,leather,brass="282931","49372C","D5A153"
	local medic,porter,watch=role=="soigneur",role=="docker",role=="veilleur"
	local regular=role=="officier" or role=="garde" or role=="guetteur"
	local function bone(id)
		local m=Instance.new("Model")
		m.Name=id
		m.Parent=model
		m.WorldPivot=F()
		rig[id]=m
		return function(n,x,y,z,w,h,d,c,matl,rot)
			return part(m,n,F(x,y,z)*(rot or F()),V(w,h,d),c,matl)
		end
	end
	local torso=bone("Veste")
	torso("Tunique",0,0,0,1.88,1.99,1,cloth,mat.Fabric)
	torso("Ceinturon",0,-.7,0,1.95,.32,1.1,leather)
	torso("Boucle",0,-.7,-.58,.42,.25,.08,brass,mat.Metal)
	torso("Col",0,.85,0,1.99,.32,1.12,medic and "A03931" or regular and "202F34" or "D6C5A3",mat.Fabric)
	torso("Bandoulière",0,.04,-.54,.21,2.1,.09,leather,mat.Leather,A(0,0,.81))
	torso("Sacoche",.48,-.41,.63,.94,.85,.39,"785236",mat.Leather)
	if regular or watch then
		torso("Cape",0,-.43,.67,2.01,2.74,.19,"234744",mat.Fabric,A(-.12,0,0))
		torso("Grade",-.53,.32,-.61,.39,.39,.09,brass,mat.Metal,A(0,0,pi/4))
		for _,s in {-1,1} do torso("Épaulette",s*1.28,.97,0,.76,.19,1.07,leader and brass or leather) end
	elseif medic or role=="marchand" then
		torso("Tablier",0,-.23,-.6,1.4,1.85,.13,"F2E2C2",mat.Fabric)
		if medic then
			torso("Secours",0,.15,-.68,.78,.23,.05,"B5352A")
			torso("Secours",0,.15,-.69,.23,.78,.05,"B5352A")
		end
	end
	local head=bone("Tête")
	local eyes={}
	local face=head("Visage",0,0,0,1.37,1.32,1.23,skin)
	local mesh=Instance.new("SpecialMesh")
	mesh.MeshType=Enum.MeshType.Head
	mesh.Scale=V(1.14,1.12,1.14)
	mesh.Parent=face
	for _,s in {-1,1} do
		table.insert(eyes,head("Œil",s*.265,.018,-.654,.098,.157,.075,"26242A"))
		head("Sourcil",s*.292,.19,-.644,.25,.052,.07,hair,nil,A(0,0,s*.14))
		head("Mèche",s*.64,.21,.03,.19,.54,1.03,hair)
	end
	local mouth=head("Bouche",0,-.28,-.672,.25,.043,.05,"753F37")
	head("Cheveux",0,.52,.025,1.48,.46,1.38,hair)
	head("Nuque",0,.02,.51,1.4,.85,.46,hair)
	if regular or watch or porter then
		local cap=porter and "805039" or cast==4 and "4B5334" or cast==5 and "723831" or dark
		head("Képi",0,.69,0,1.63,.45,1.54,cap,mat.Fabric)
		head("Visière",0,.47,-.32,1.68,.115,1.53,cap)
		head("Insigne",0,.68,-.796,.19,.19,.06,brass,mat.Metal,A(0,0,.785))
	elseif medic then
		head("Coiffe",0,.58,.13,1.59,.48,1.32,"F1E3C6",mat.Fabric)
		head("Ruban",0,.44,-.57,1.47,.12,.17,"AD4939",mat.Fabric)
	else
		head("Frange",.29,.34,-.6,.64,.26,.18,hair,nil,A(0,0,.34))
	end
	if cast==1 or cast==3 then
		for _,s in {-1,1} do head("Moustache",s*.146,-.186,-.663,.32,.115,.08,hair,nil,A(0,0,-s*.2)) end
		if cast==3 then head("Barbe",0,-.5,-.4,1.08,.27,.54,hair) end
	elseif cast==4 or cast==5 or cast==2 then
		head("Chignon",0,.06,.93,.91,.72,.69,hair)
		for _,s in {-1,1} do head("Favori",s*.64,-.14,.11,.18,.72,.68,hair) end
		if cast==4 then torso("Foulard",0,.7,-.603,1.82,.33,.23,"974736",mat.Fabric) end
	elseif cast==6 then
		head("Barbe",0,-.5,-.4,1.02,.29,.54,hair)
		head("Bandeau",0,.54,-.74,1.61,.12,.17,"7F462C")
	end
	for _,s in {-1,1} do
		local leg=bone("Jambe"..s)
		leg("Pantalon",0,-.69,0,.82,1.34,.83,dark,mat.Fabric)
		leg("Botte",0,-1.62,-.09,.86,.75,1,leather,mat.Leather)
		leg("Semelle",0,-1.94,-.12,.88,.14,1.08,"242326")
		local arm=bone("Bras"..s)
		arm("Manche",0,-.67,0,.71,1.49,.86,cloth,mat.Fabric)
		arm("Revers",0,-1.34,0,.739,.26,.89,regular and brass or leather)
		arm("Main",0,-1.67,0,.65,.53,.74,skin)
		end
	if watch then
		local lamp=bone("Lanterne")
		lamp("Anse",0,.60,0,.08,.54,.08,dark)
		lamp("Verre",0,0,0,.58,.75,.58,"FFCD73",mat.Neon)
		lamp("Chapeau",0,.38,0,.74,.12,.74,dark)
		lamp("Fond",0,-.37,0,.74,.14,.74,dark)
		local bulb=lamp("Flamme",0,0,0,.25,.25,.25,"FFCF7F",mat.Neon)
		local light=Instance.new("PointLight")
		light.Color=Color3.fromRGB(255,176,77)
		light.Range=14
		light.Brightness=2.2
		light.Parent=bulb
	end
	if porter then
		local box=bone("Marchandises")
		box("Caisse",0,0,0,2.05,1.32,1.38,"A36D42",mat.WoodPlanks)
		for _,s in {-1,1} do box("Bride",s*.74,0,0,.14,1.38,1.43,"4B3F35",mat.Metal) end
	end
	local move=route.b and (route.b-route.a)
	local length=move and move.Magnitude or 0
	local duration=length/(route.speed or 4)
	local phase=(i*1.874)%6.28
	local frame=-1
	local facing=route.yaw or 0
	local function update(time,eye,playerPos,origin,force)
		local pos=origin+route.a
		local yaw=facing+pi
		local gait=0
		local legCycle=time*1.6+phase
		if move then
			local cycle=duration+1.4
			local clock=(time+i*1.327)%(2*cycle)
			local turn=clock>=cycle
			local step=clock%cycle
			local k=math.min(1,step/duration)
			local fraction=turn and (1-k) or k
			pos+=move*fraction
			local u=math.clamp((step-duration-.32)/.78,0,1)
			yaw=math.atan2(-move.X,-move.Z)+(turn and pi or 0)+pi*u*u*(3-2*u)
			gait=math.clamp(math.min(step,duration-step)*4,0,1)
			legCycle=phase+step*route.speed*1.48
		end
		local dist=(pos-eye).Magnitude
		local rate=dist<42 and 45 or dist<125 and 22 or dist<235 and 10 or 3
		if not force and (dist>420 or time-frame<1/rate) then return end
		frame=time
		local around=F(pos)*A(0,yaw,0)
		local localPlayer=around:PointToObjectSpace(playerPos)
		local nearby=localPlayer.Magnitude<19 and localPlayer.Z<0 and not move
		local look=nearby and math.clamp(math.atan2(-localPlayer.X,-localPlayer.Z),-.77,.77) or .27*sin(time*.95+phase)
		local gesture=math.clamp(1.5*sin(time*1.25+phase),0,1)
		local talk=leader and time>2.42 and time<5.4
		if leader then
			if talk then
				look*=.25
				gesture=math.clamp(1.43*sin((time-2.45)*1.18),0,1)
			end
			local blink=time%4.6<.11
			for _,eyePart in eyes do eyePart.Size=V(.098,blink and .028 or .157,.075) end
			mouth.Size=V(.25,talk and (.043+.11*math.abs(sin(time*11)*cos(time*4))) or .043,.05)
		end
		local breath=.04*sin(2.4*time+phase)
		local stride=sin(legCycle)*gait
		local lean=(medic and .17*gesture or 0)+(route.speed or 0)*gait*.018
		local chest=around*F(0,3+breath+.105*gait*math.abs(cos(legCycle)),0)*A(-lean,.075*stride,0)
		rig.Veste:PivotTo(chest)
		rig["Tête"]:PivotTo(chest*F(0,1.68,0)*A(.055*sin(time*2.6+phase)-lean*.5,look,0))
		for _,s in {-1,1} do
			local leg=around*F(s*.46,2+.28*math.max(0,s*cos(legCycle))*gait,0)*A(s*.53*stride,0,0)
			rig["Jambe"..s]:PivotTo(leg)
			local pitch=-s*.39*stride+.04*sin(time*2+phase)
			local roll=s*.075
			if porter then pitch=1.38 roll=-s*.08
			elseif watch and s==1 then pitch=.23+.05*gesture+(leader and .84*gesture or 0)
			elseif s==1 and not move then
				if medic then pitch=.69+.39*gesture
				elseif role=="officier" or role=="guetteur" then pitch=.42+1.3*gesture roll=.22*gesture
				else pitch=.18+.86*gesture end
			end
			local arm=chest*F(s*1.31,.8,0)*A(pitch,0,roll)
			rig["Bras"..s]:PivotTo(arm)
			if s==1 and watch then
				-- La lanterne reste verticale pendant que le bras monte.
				rig.Lanterne:PivotTo(arm*F(0,-1.89,0)*A(0,0,-roll)*A(-pitch+lean,0,0)*F(0,-.85,0))
			end
		end
		if porter then rig.Marchandises:PivotTo(chest*F(0,.15,-1.24)) end
	end
	model.Parent=parent
	return update
end
-- Petits groupes d'oiseaux. Leur trajectoire passe au-dessus des lieux de la mission.
local function flock(parent,sector)
	local port=sector=="Port"
	local ruins=sector=="Ruines"
	local center=({Port=V(0,93,-258),Ruines=V(16,123,-277),Rempart=V(0,101,-287)})[sector]
	if not center then return end
	local model=Instance.new("Model")
	model.Name=port and "Mouettes" or "Corneilles"
	model.Parent=parent
	local birds={}
	local color=port and "ECE7D8" or "28282B"
	for i=1,(port and 9 or 6) do
		local function piece(n,size,c)
			return part(model,n,F(),size,c)
		end
		local body=piece("Corps",V(.55,.53,1.96),color)
		body.Shape=Enum.PartType.Ball
		birds[i]={body,
			piece("Aile",V(1.7,.14,.76),color),piece("Aile",V(1.7,.14,.76),color),
			piece("Pointe",V(1.48,.1,.51),"303237"),piece("Pointe",V(1.48,.1,.51),"303237")}
	end
	local prev=-1
	return function(t,origin)
		if t-prev<.041 then return end
		prev=t
		for i,bird in birds do
			local a=t*.2+i*.13-1.08
			local x=(port and 118 or 93)+sin(i*7)*18
			local z=ruins and 48 or 74
			local pos=origin+center+V(x*sin(a),sin(t*.72+i)*3.2+cos(i*13.4)*7,z*cos(a))
			local fly=CFrame.lookAt(pos,pos+V(x*cos(a),cos(t*.72+i)*9,-z*sin(a)))*A(0,0,-.19)
			bird[1].CFrame=fly
			local angle=.16+sin(t*5.7+i)*.45*math.max(0,cos(t*.91+i*.49))
			for j=2,3 do
				local sign=j==2 and -1 or 1
				local joint=fly*A(0,0,angle*sign)
				bird[j].CFrame=joint*F(sign*.85,0,0)
				bird[j+2].CFrame=joint*F(sign*1.65,0,0)*A(0,-sign*.43,-sign*.28)*F(sign*.72,0,0)
			end
		end
	end
end
function People.create(parent,book,sector,shot,origin)
	local fly=flock(parent,sector)
	local actors={}
	local function add(route,index)
		table.insert(actors,actor(parent,route,index))
	end
	add({role=shot.role,a=shot.actor,cast=shot.index},0)
	for i,route in book.routes[sector] do add(route,i) end
	local function render(t,eye,pos,force)
		if fly then fly(t,origin) end
		for _,fn in actors do fn(t,eye,pos,origin,force) end
	end
	render(0,origin,origin,true)
	return render
end
return People