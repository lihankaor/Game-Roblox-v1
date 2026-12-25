-- HanhDong: tìm đường tránh vật cản + thư viện hành động mới cho diễn viên.
-- Tool Phim Huyền ghi mã này vào ReplicatedStorage.PhimHuyen.HanhDong mỗi lần "Nạp phim".
-- DaoDien gọi: M.khoiTao(ctx), M.timDuong(a, tu, den), M.datLai(a), M.lam(a, khongDau, goc)
-- Danh sách hành động được tool đọc từ các dòng them({...}, "nhóm", "đối tượng", ...) bên dưới.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local M = {}
local C: any = nil -- ngữ cảnh từ DaoDien

---------------------------------------------------------------- tiện ích
local function tw(obj: Instance, props: any, t: number, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local x = TweenService:Create(obj, TweenInfo.new(math.max(t, 0.01), style or Enum.EasingStyle.Sine, dir or Enum.EasingDirection.InOut), props)
	x:Play()
	return x
end
local function cho(t: number)
	task.wait(t)
end
local function phang(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end
local function dienVienFolder(): Instance?
	return workspace:FindFirstChild("DienVien")
end

-- mặt đất ngay dưới một điểm (bỏ qua diễn viên)
-- những thứ KHÔNG phải mặt đất để đứng: diễn viên + đồ vật cầm được (DoVat: trứng, vương miện, bóng...).
-- 2026-12-22: mốc "bục chiến thắng" trùng chỗ đặt vương miện -> tia dò đất chạm đỉnh vương miện, Luna bị đặt
-- ĐỨNG TRÊN quả cầu vương miện (chân lún vào đồ vật). Đồ vật vẫn là VẬT CẢN khi đi/đứng, chỉ không phải sàn.
function M.khongPhaiNen(): { Instance }
	local ds = { dienVienFolder() :: Instance }
	for _, c in workspace:GetChildren() do
		local dv = c:FindFirstChild("DoVat")
		if dv then
			table.insert(ds, dv)
		end
	end
	return ds
end

function M.matDat(p: Vector3): number
	local t = RaycastParams.new()
	t.FilterType = Enum.RaycastFilterType.Exclude
	t.FilterDescendantsInstances = M.khongPhaiNen()
	t.RespectCanCollide = true
	local kq = workspace:Raycast(p + Vector3.new(0, 1, 0), Vector3.new(0, -60, 0), t)
	return if kq then kq.Position.Y else 0
end

-- nửa bề ngang thân quanh trục người, tính một lần
function M.nuaNgang(a): number
	if a._nuaNgang then
		return a._nuaNgang
	end
	local r = 1
	if a.model and a.root then
		-- chỉ đầu và mình (tay mỏng, vung theo bước; tính cả tay thì lối hẹp giữa bàn ghế bị chặn hết)
		for _, n in { "Head", "UpperTorso", "LowerTorso", "Torso" } do
			local p = a.model:FindFirstChild(n)
			if p and p:IsA("BasePart") then
				local lp = a.root.CFrame:PointToObjectSpace(p.Position)
				r = math.max(r, math.sqrt(lp.X * lp.X + lp.Z * lp.Z) + math.max(p.Size.X, p.Size.Z) / 2)
			end
		end
	end
	r = math.min(r, 3)
	a._nuaNgang = r
	return r
end

-- 2026-12-16: điểm thấp nhất thật của thân (tính cả khi nằm, nghiêng: hộp xoay của từng bộ phận)
function M.dayThan(a): number
	local thap = math.huge
	if not a.model then
		return thap
	end
	for _, p in a.model:GetDescendants() do
		if p:IsA("BasePart") and p ~= a.root and p.Transparency < 1 and not p:FindFirstAncestorWhichIsA("Accessory") then
			local cf, s = p.CFrame, p.Size
			local cao = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
			thap = math.min(thap, cf.Position.Y - cao / 2)
		end
	end
	return thap
end

-- chuyển thân tới cfDich trong tg giây (ngã, đứng dậy...), từng khung hình giữ bộ phận thấp nhất không xuống dưới mặt đất
-- (khi đang xoay, đầu to / tay chân quét qua sàn): thay cho tween thẳng
function M.chuyenSatDat(a, cfDich: CFrame, tg: number, kieu: Enum.EasingStyle?)
	local cfDau = a.root.CFrame
	local dat = M.matDat(Vector3.new(cfDich.X, math.max(cfDau.Y, cfDich.Y) + 0.5, cfDich.Z))
	local bd = os.clock()
	while true do
		local k = math.min((os.clock() - bd) / math.max(tg, 0.01), 1)
		local al = TweenService:GetValue(k, kieu or Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local cf = cfDau:Lerp(cfDich, al)
		a.root.CFrame = cf
		local thap = M.dayThan(a)
		if thap < dat + 0.02 and thap > dat - 5 then
			a.root.CFrame = cf + Vector3.new(0, dat + 0.02 - thap, 0)
		end
		if k >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
end

-- nằm / ngồi / quỳ: đẩy cả người lên hoặc hạ xuống cho bộ phận thấp nhất vừa chạm mặt đất (không lún sàn, không lơ lửng)
function M.satDat(a, tg: number?): number
	if not a.root then
		return 0
	end
	local thap = M.dayThan(a)
	if thap == math.huge then
		return 0
	end
	local dat = M.matDat(a.root.Position + Vector3.new(0, 1, 0))
	local lech = dat + 0.05 - thap
	if math.abs(lech) < 0.15 or math.abs(lech) > 5 then
		return 0
	end
	local dich = a.root.CFrame + Vector3.new(0, lech, 0)
	if tg and tg > 0 then
		TweenService:Create(a.root, TweenInfo.new(tg, Enum.EasingStyle.Quad), { CFrame = dich }):Play()
	else
		a.root.CFrame = dich
	end
	return lech
end

---------------------------------------------------------------- TÌM ĐƯỜNG (A* trên lưới 1 stud)
local BAN_KINH = 1.35 -- nửa bề ngang người + khoảng hở

local function heapDay(h, f, n)
	table.insert(h, n)
	local i = #h
	while i > 1 do
		local p = i // 2
		if f[h[p]] <= f[h[i]] then
			break
		end
		h[p], h[i] = h[i], h[p]
		i = p
	end
end
local function heapLay(h, f)
	local dau = h[1]
	local cuoi = table.remove(h)
	if #h > 0 then
		h[1] = cuoi
		local i = 1
		while true do
			local l, r, nho = i * 2, i * 2 + 1, i
			if l <= #h and f[h[l]] < f[h[nho]] then
				nho = l
			end
			if r <= #h and f[h[r]] < f[h[nho]] then
				nho = r
			end
			if nho == i then
				break
			end
			h[i], h[nho] = h[nho], h[i]
			i = nho
		end
	end
	return dau
end

-- trả về các điểm (vị trí HumanoidRootPart) để đi lần lượt; điểm cuối có thể lệch khỏi đích nếu đích nằm trong vật cản
function M.timDuong(a, tu: Vector3, den: Vector3): { Vector3 }
	local cg = a.caoGoc
	local chanTu, chanDen = tu.Y - cg, den.Y - cg
	if math.abs(chanDen - chanTu) > 2.5 or a.trangThai == "leo" or a.trangThai == "tren" then
		return { den }
	end
	if phang(den - tu).Magnitude < 1.5 then
		return { den }
	end
	-- người ngồi trên xe chiếm chỗ rộng hơn
	-- 2026-12-16: mỗi người một bề ngang thật (Tank to, đầu chibi to): đi sát cột, góc quầy không bị xuyên vào thân
	-- 2026-12-22: +0.5 cho tay vung khi chạy (trước chỉ tính đầu + mình -> chạy sát cột cổng thì tay quệt xuyên cột)
	local BAN_KINH = if a.trenXe then 2.4 else math.max(BAN_KINH, M.nuaNgang(a) + 0.85)
	local mucChan = math.max(chanTu, chanDen)
	local minX, maxX = math.min(tu.X, den.X) - 22, math.max(tu.X, den.X) + 22
	local minZ, maxZ = math.min(tu.Z, den.Z) - 22, math.max(tu.Z, den.Z) + 22
	local O = math.max(1, math.max(maxX - minX, maxZ - minZ) / 200)
	local NX, NZ = math.ceil((maxX - minX) / O) + 1, math.ceil((maxZ - minZ) / O) + 1
	local chan = table.create(NX * NZ, false)
	local function chiSo(ix, iz)
		return ix * NZ + iz + 1
	end
	local function oCua(p: Vector3)
		return math.clamp(math.floor((p.X - minX) / O + 0.5), 0, NX - 1), math.clamp(math.floor((p.Z - minZ) / O + 0.5), 0, NZ - 1)
	end
	local function tamO(ix, iz)
		return minX + ix * O, minZ + iz * O
	end
	-- vật cản: khối có phần nằm trong dải cao từ mắt cá tới đầu
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = { dienVienFolder() :: Instance, a.xe and a.xe.model :: any }
	op.RespectCanCollide = false
	local bang = workspace:GetPartBoundsInBox(CFrame.new((minX + maxX) / 2, mucChan + 3.3, (minZ + maxZ) / 2),
		Vector3.new(maxX - minX, 5.2, maxZ - minZ), op)
	local yKiem = mucChan + 2
	for _, p in bang do
		if p:IsA("Terrain") or (not p.CanCollide and p.Transparency > 0.9) or not p.CanQuery then
			continue
		end
		local cf, s = p.CFrame, p.Size
		-- bỏ mặt sàn (đỉnh thấp hơn mắt cá)
		local cao = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
		if p.Position.Y + cao / 2 <= mucChan + 0.75 or p.Position.Y - cao / 2 >= mucChan + 5.6 then
			continue
		end
		local rx = math.abs(cf.RightVector.X) * s.X + math.abs(cf.UpVector.X) * s.Y + math.abs(cf.LookVector.X) * s.Z
		local rz = math.abs(cf.RightVector.Z) * s.X + math.abs(cf.UpVector.Z) * s.Y + math.abs(cf.LookVector.Z) * s.Z
		local x0, z0 = oCua(Vector3.new(p.Position.X - rx / 2 - BAN_KINH, 0, p.Position.Z - rz / 2 - BAN_KINH))
		local x1, z1 = oCua(Vector3.new(p.Position.X + rx / 2 + BAN_KINH, 0, p.Position.Z + rz / 2 + BAN_KINH))
		local py = math.clamp(yKiem, p.Position.Y - cao / 2, p.Position.Y + cao / 2)
		local tron = p.Shape == Enum.PartType.Ball and p:IsA("Part")
		for ix = x0, x1 do
			for iz = z0, z1 do
				local wx, wz = tamO(ix, iz)
				local lp = cf:PointToObjectSpace(Vector3.new(wx, py, wz))
				local trong
				if tron then
					trong = lp.Magnitude <= s.X / 2 + BAN_KINH
				else
					trong = math.abs(lp.X) <= s.X / 2 + BAN_KINH and math.abs(lp.Z) <= s.Z / 2 + BAN_KINH
						and math.abs(lp.Y) <= s.Y / 2 + BAN_KINH
				end
				if trong then
					chan[chiSo(ix, iz)] = true
				end
			end
		end
	end
	-- người khác (đang đứng hoặc đã giữ chỗ) là vật cản tròn
	local nguoi = {}
	for _, b in C.danhSach do
		if b ~= a and b.coMat then
			table.insert(nguoi, b.root.Position)
			if b.xe then
				-- xe của người khác (đang chạy hoặc đỗ): chặn cả đầu và đuôi xe
				local cf = b.xe.model:GetPivot()
				table.insert(nguoi, (cf * CFrame.new(0, 0, -1.6)).Position)
				table.insert(nguoi, (cf * CFrame.new(0, 0, 1.6)).Position)
			end
			local g = C.giuCho[b]
			if g then
				table.insert(nguoi, g)
			end
		end
	end
	for _, q in nguoi do
		local r = 1.5 + BAN_KINH * 0.6 + (if a.trenXe then 0.8 else 0)
		local x0, z0 = oCua(q - Vector3.new(r, 0, r))
		local x1, z1 = oCua(q + Vector3.new(r, 0, r))
		for ix = x0, x1 do
			for iz = z0, z1 do
				local wx, wz = tamO(ix, iz)
				if (Vector3.new(wx, 0, wz) - phang(q)).Magnitude <= r then
					chan[chiSo(ix, iz)] = true
				end
			end
		end
	end
	local sx, sz = oCua(tu)
	local gx, gz = oCua(den)
	-- đang kẹt trong vật cản: mở lối quanh chỗ đứng
	for dx = -1, 1 do
		for dz = -1, 1 do
			local x, z = sx + dx, sz + dz
			if x >= 0 and x < NX and z >= 0 and z < NZ then
				chan[chiSo(x, z)] = false
			end
		end
	end
	-- đích bị chắn: lấy ô trống gần nhất
	local dichMoi = den
	if chan[chiSo(gx, gz)] then
		local tot, kc = nil, math.huge
		for r = 1, 12 do
			for dx = -r, r do
				for dz = -r, r do
					if math.max(math.abs(dx), math.abs(dz)) == r then
						local x, z = gx + dx, gz + dz
						if x >= 0 and x < NX and z >= 0 and z < NZ and not chan[chiSo(x, z)] then
							local wx, wz = tamO(x, z)
							local d = (Vector3.new(wx, 0, wz) - phang(tu)).Magnitude * 0.15 + math.sqrt(dx * dx + dz * dz)
							if d < kc then
								tot, kc = { x, z }, d
							end
						end
					end
				end
			end
			if tot then
				break
			end
		end
		if not tot then
			return { tu } -- quanh đích toàn vật cản: đứng yên, không đi xuyên vào
		end
		gx, gz = tot[1], tot[2]
		local wx, wz = tamO(gx, gz)
		dichMoi = Vector3.new(wx, den.Y, wz)
	end
	-- A*
	local G, F, Cha, Dong = {}, {}, {}, {}
	local mo = {}
	local bd, kt = chiSo(sx, sz), chiSo(gx, gz)
	local function h(ix, iz)
		local dx, dz = math.abs(ix - gx), math.abs(iz - gz)
		return (dx + dz) + (1.4142 - 2) * math.min(dx, dz)
	end
	G[bd] = 0
	F[bd] = h(sx, sz)
	heapDay(mo, F, bd)
	local timThay, dem = false, 0
	-- ô tới được gần đích nhất: không có đường (đích nằm sau hàng rào kín, trong tường...) thì đi tới đây
	local ganNhat, hGanNhat = bd, h(sx, sz)
	local HUONG = { { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 }, { 1, 1, 1.4142 }, { 1, -1, 1.4142 }, { -1, 1, 1.4142 }, { -1, -1, 1.4142 } }
	while #mo > 0 do
		local n = heapLay(mo, F)
		if Dong[n] then
			continue
		end
		if n == kt then
			timThay = true
			break
		end
		do
			local hn = h((n - 1) // NZ, (n - 1) % NZ)
			if hn < hGanNhat then
				ganNhat, hGanNhat = n, hn
			end
		end
		Dong[n] = true
		dem += 1
		if dem > 60000 then
			break
		end
		local ix, iz = (n - 1) // NZ, (n - 1) % NZ
		for _, d in HUONG do
			local x, z = ix + d[1], iz + d[2]
			if x >= 0 and x < NX and z >= 0 and z < NZ then
				local m = chiSo(x, z)
				-- đi chéo không được lách qua góc vật cản
				if not chan[m] and not Dong[m] and (d[3] == 1 or (not chan[chiSo(ix + d[1], iz)] and not chan[chiSo(ix, iz + d[2])])) then
					local g = G[n] + d[3]
					if G[m] == nil or g < G[m] then
						G[m] = g
						F[m] = g + h(x, z)
						Cha[m] = n
						heapDay(mo, F, m)
					end
				end
			end
		end
	end
	if not timThay then
		-- 2026-12-22: TRƯỚC ĐÂY trả về { den } = đi thẳng XUYÊN rào/tường tới đích. Giờ: tới ô gần đích nhất
		-- mà đi được (dừng trước hàng rào), không bao giờ đi xuyên vật cản.
		if ganNhat == bd then
			return { tu }
		end
		kt = ganNhat
		local wx, wz = tamO((kt - 1) // NZ, (kt - 1) % NZ)
		dichMoi = Vector3.new(wx, den.Y, wz)
	end
	local o = {}
	local n = kt
	while n do
		table.insert(o, 1, n)
		n = Cha[n]
	end
	-- nắn đường: bỏ các điểm giữa nếu nhìn thẳng thấy nhau
	local function thay(n1, n2)
		local x1, z1 = (n1 - 1) // NZ, (n1 - 1) % NZ
		local x2, z2 = (n2 - 1) // NZ, (n2 - 1) % NZ
		local buoc = math.max(math.abs(x2 - x1), math.abs(z2 - z1)) * 3
		for i = 1, buoc - 1 do
			local k = i / buoc
			local x, z = math.floor(x1 + (x2 - x1) * k + 0.5), math.floor(z1 + (z2 - z1) * k + 0.5)
			if chan[chiSo(x, z)] then
				return false
			end
		end
		return true
	end
	local kq = {}
	local i = 1
	while i < #o do
		local j = #o
		while j > i + 1 and not thay(o[i], o[j]) do
			j -= 1
		end
		local x, z = tamO((o[j] - 1) // NZ, (o[j] - 1) % NZ)
		table.insert(kq, Vector3.new(x, tu.Y, z))
		i = j
	end
	if #kq == 0 then
		return { if timThay then dichMoi else Vector3.new(dichMoi.X, tu.Y, dichMoi.Z) }
	end
	-- chỉ thay điểm cuối bằng đích thật khi đã TÌM THẤY đường tới đích (đường dở dang: dừng ở ô gần nhất)
	kq[#kq] = if not timThay or chan[chiSo(oCua(den))] then Vector3.new(kq[#kq].X, den.Y, kq[#kq].Z) else den
	return kq
end

---------------------------------------------------------------- KHỚP XƯƠNG (tạo dáng)
-- tên ngắn -> khớp R15. Góc (độ): x = gập trước/sau, y = xoay, z = dang ngang
local TEN_KHOP = {
	dau = "Neck", lung = "Waist", vt = "LeftShoulder", vp = "RightShoulder", kt = "LeftElbow", kp = "RightElbow",
	tt = "LeftWrist", tp = "RightWrist", ht = "LeftHip", hp = "RightHip", gt = "LeftKnee", gp = "RightKnee",
	ct = "LeftAnkle", cp = "RightAnkle",
}
-- nhân vật R6 (Motor6D) chỉ có vai, hông, cổ
local TEN_R6 = {
	Neck = "Neck", LeftShoulder = "Left Shoulder", RightShoulder = "Right Shoulder", LeftHip = "Left Hip", RightHip = "Right Hip",
}
local function khop(a)
	if a._khop then
		return a._khop
	end
	local t = {}
	for _, j in a.model:GetDescendants() do
		if j:IsA("AnimationConstraint") and j.Attachment0 then
			t[j.Name] = { o = j.Attachment0, p = "CFrame", goc = j.Attachment0.CFrame }
		elseif j:IsA("Motor6D") then
			t[j.Name] = { o = j, p = "C0", goc = j.C0 }
		end
	end
	for r15, r6 in TEN_R6 do
		if not t[r15] and t[r6] then
			t[r15] = t[r6]
			t[r6] = nil
		end
	end
	a._khop = t
	return t
end

-- độ trễ (giây) của từng khớp khi vào dáng: thân -> vai/cổ -> khuỷu -> cổ tay (đuôi chuyển động)
local TRE_KHOP = {
	Neck = 0.025, LeftShoulder = 0.03, RightShoulder = 0.03, ["Left Shoulder"] = 0.03, ["Right Shoulder"] = 0.03,
	LeftElbow = 0.06, RightElbow = 0.06, LeftWrist = 0.085, RightWrist = 0.085,
	LeftKnee = 0.03, RightKnee = 0.03, LeftAnkle = 0.05, RightAnkle = 0.05,
}
-- đặt dáng: các khớp không nhắc tới trở về tư thế gốc
local function dang(a, tuThe: { [string]: { number } }?, tg: number?, kieu: Enum.EasingStyle?)
	local k = khop(a)
	local dat = {}
	for ngan, g in tuThe or {} do
		dat[TEN_KHOP[ngan] or ngan] = g
	end
	a._dangSo = (a._dangSo or 0) + 1
	local so = a._dangSo
	local t0 = tg or 0.2
	for ten, j in k do
		local g = dat[ten]
		-- xoay trong hệ toạ độ của phần cha (đúng cho cả R15 lẫn R6)
		local cf = if g
			then CFrame.new(j.goc.Position) * CFrame.Angles(math.rad(g[1] or 0), math.rad(g[2] or 0), math.rad(g[3] or 0)) * j.goc.Rotation
			else j.goc
		if j.o[j.p] ~= cf then
			-- vào dáng: bật nhanh, hơi vượt rồi dội lại (Back Out) cho động tác "có lực" như kênh gốc;
			-- về tư thế thường: êm (Sine)
			local st = kieu or (if g then Enum.EasingStyle.Back else Enum.EasingStyle.Sine)
			local hg = if g and not kieu then Enum.EasingDirection.Out else Enum.EasingDirection.InOut
			-- chuyển động kế tiếp (overlap): thân dẫn trước, vai theo sau, khuỷu/cổ tay trễ thêm một nhịp
			-- như roi quất -> động tác mềm và có trọng lượng, không cứng đồng loạt như rô-bốt
			local tre = (TRE_KHOP[ten] or 0) * math.clamp(t0 / 0.2, 0.5, 1.5)
			if tre <= 0 then
				tw(j.o, { [j.p] = cf }, t0, st, hg)
			else
				task.delay(tre, function()
					if a._dangSo == so then -- đã có dáng mới thì bỏ, không ghi đè
						tw(j.o, { [j.p] = cf }, math.max(0.05, t0 - tre * 0.5), st, hg)
					end
				end)
			end
		end
	end
	a._coDang = tuThe ~= nil and next(tuThe) ~= nil
end

---------------------------------------------------------------- LỚP "SỐNG" (thở, đung đưa, cử chỉ khi nói)
-- Kênh gốc: nhân vật không bao giờ đứng đơ — luôn thở nhẹ, tay hơi dang, đầu nghiêng;
-- khi nói thì gật gù, nghiêng đầu, chồm người và khoa tay. Lớp này chỉ chạy khi diễn viên rảnh
-- (không làm hành động, không ngồi/nằm/lái xe, không đi), và tự nhường nếu khớp bị nơi khác điều khiển.
local KHOP_SONG = { "Neck", "Waist", "LeftShoulder", "RightShoulder", "LeftElbow", "RightElbow" }
local CU_CHI = {
	{ RightShoulder = { 55, 0, -15 }, RightElbow = { 35, 0, 0 } }, -- đưa tay phải ra về phía người nghe
	{ LeftShoulder = { 45, 0, -25 }, RightShoulder = { 45, 0, 25 }, LeftElbow = { 30, 0, 0 }, RightElbow = { 30, 0, 0 } }, -- ngửa hai tay giải thích
	{ RightShoulder = { 80, 0, -5 }, RightElbow = { 10, 0, 0 } }, -- chỉ tay
	{ LeftShoulder = { 55, 0, 15 }, LeftElbow = { 35, 0, 0 } }, -- tay trái ra
	{ LeftShoulder = { 0, 0, -28 }, RightShoulder = { 0, 0, 28 }, LeftElbow = { 25, 0, 0 }, RightElbow = { 25, 0, 0 } }, -- nhún vai dang tay
}
-- 2026-12-23 học kênh gốc: người nói múa tay TO và đúng cảm xúc của mình
local CU_CHI_CX = {
	gian = {
		{ LeftShoulder = { 62, 0, -12 }, RightShoulder = { 62, 0, 12 }, LeftElbow = { 28, 0, 0 }, RightElbow = { 28, 0, 0 } }, -- hai nắm tay chĩa tới
		{ RightShoulder = { 95, 0, 0 }, RightElbow = { 5, 0, 0 } }, -- chỉ thẳng mặt
		{ LeftShoulder = { 20, 0, -40 }, RightShoulder = { 20, 0, 40 }, LeftElbow = { 40, 0, 0 }, RightElbow = { 40, 0, 0 } }, -- xòe tay quát
	},
	soc = {
		{ LeftShoulder = { 150, 0, -28 }, RightShoulder = { 150, 0, 28 }, LeftElbow = { 18, 0, 0 }, RightElbow = { 18, 0, 0 } }, -- giơ hai tay
		{ LeftShoulder = { 80, 0, -18 }, RightShoulder = { 80, 0, 18 }, LeftElbow = { 70, 0, 0 }, RightElbow = { 70, 0, 0 } }, -- tay lên mặt
	},
	cuoi = {
		{ LeftShoulder = { 140, 0, -40 }, RightShoulder = { 140, 0, 40 }, LeftElbow = { 15, 0, 0 }, RightElbow = { 15, 0, 0 } }, -- giơ chữ V
		{ RightShoulder = { 165, 0, 8 }, RightElbow = { 55, 0, 0 } }, -- đấm lên trời
		{ LeftShoulder = { 45, 0, -25 }, RightShoulder = { 45, 0, 25 }, LeftElbow = { 30, 0, 0 }, RightElbow = { 30, 0, 0 } },
	},
	buon = {
		{ LeftShoulder = { 70, 0, -20 }, RightShoulder = { 70, 0, 20 }, LeftElbow = { 105, 0, 0 }, RightElbow = { 105, 0, 0 } }, -- ôm mặt
		{ LeftShoulder = { 10, 0, 12 }, RightShoulder = { 10, 0, -12 } }, -- buông thõng
	},
}
local function gocKhop(j, x: number, y: number, z: number): CFrame
	return CFrame.new(j.goc.Position) * CFrame.Angles(math.rad(x), math.rad(y), math.rad(z)) * j.goc.Rotation
end
local function gan(c1: CFrame, c2: CFrame): boolean
	if (c1.Position - c2.Position).Magnitude > 1e-3 then
		return false
	end
	local _, g = (c1:Inverse() * c2):ToAxisAngle()
	return math.abs(g) < 0.003
end
-- trả các khớp lớp sống về gốc ngay (trước khi làm hành động)
local function songTat(a)
	if not a._songViet then
		return
	end
	local k = khop(a)
	for ten in a._songViet do
		local j = k[ten]
		if j and gan(j.o[j.p], a._songViet[ten]) then
			j.o[j.p] = j.goc
		end
	end
	a._songViet = nil
	a._songW = 0
end
local function songBan(a): boolean
	return a._dangLam or a._coDang or a.trenXe or a._haThap or a.trangThai == "nam"
		or (a.base ~= nil and a.base ~= "idle")
end
-- 2026-12-15: NGƯỜI NGHE cũng diễn (người dùng: "chỉ 1 nhân vật chuyển động, các nhân vật khác đứng yên").
-- Ai đang nói gần mình nhất (KhuonMat.noi đánh dấu NoiLuc)? -> quay đầu/thân về phía đó, gật gù, phản ứng theo cảm xúc.
local function nguoiDangNoi(a)
	if not C or not C.dienVien then
		return nil
	end
	local tot, kc = nil, 45
	for _, b in C.dienVien do
		if type(b) == "table" and b ~= a and b.head and b.head.Parent then
			local l = b.head:GetAttribute("NoiLuc")
			if typeof(l) == "number" and os.clock() - l < 1.2 then
				local d = (b.head.Position - a.head.Position).Magnitude
				if d < kc then
					tot, kc = b, d
				end
			end
		end
	end
	return tot
end
-- cảm xúc của người nói -> kiểu phản ứng của người nghe
local PHAN_UNG = {
	gian = { "giandien", "tucgian", "quat", "hamham", "nhannho" },
	soc = { "soc", "ngacnhien", "hoangloan", "sohai", "choang" },
	cuoi = { "cuoi", "cuoitoe", "cuoilan", "cuoigian", "vui", "matsao", "nhaymat", "tuman" },
	buon = { "buon", "khoc", "khocoa", "chan" },
}
local function kieuPhanUng(b): string?
	local k = b.head:GetAttribute("BieuCamRieng") or b.head:GetAttribute("BieuCam")
	if type(k) ~= "string" then
		return nil
	end
	k = string.lower(k)
	for kieu, ds in PHAN_UNG do
		for _, x in ds do
			if string.find(k, x, 1, true) then
				return kieu
			end
		end
	end
	return nil
end
local function songBuoc(a, dt: number)
	if not a.model or not a.model.Parent or not a.head then
		return
	end
	local k = khop(a)
	if songBan(a) then
		-- người khác đang điều khiển khớp: trả khớp mình đã đặt về gốc rồi buông, không ghi đè
		songTat(a)
		a._noiW, a._cuChiW = 0, 0
		return
	end
	-- khớp bị nơi khác (DaoDien) đổi mà không phải do lớp sống: nhường cho tới khi khớp về gốc
	for _, ten in KHOP_SONG do
		local j = k[ten]
		if j then
			local cu = a._songViet and a._songViet[ten]
			local hien = j.o[j.p]
			if not ((cu and gan(hien, cu)) or gan(hien, j.goc)) then
				a._songViet = nil
				a._songW = 0
				return
			end
		end
	end
	local t = os.clock() + (a._songPha or 0)
	a._songW = math.min(1, (a._songW or 0) + dt / 0.5)
	local w = a._songW
	-- đang nói? (KhuonMat.noi đánh dấu NoiLuc mỗi lần nhép miệng)
	local luc = a.head:GetAttribute("NoiLuc")
	local dangNoi = typeof(luc) == "number" and os.clock() - luc < 0.45
	a._noiW = math.clamp((a._noiW or 0) + (if dangNoi then dt / 0.25 else -dt / 0.5), 0, 1)
	local n = a._noiW
	-- cử chỉ tay khi nói: đổi mỗi 1.4–2.4 giây
	if n > 0.5 and os.clock() > (a._cuChiDen or 0) then
		local kieuMinh = kieuPhanUng(a)
		local dsCx = kieuMinh and CU_CHI_CX[kieuMinh]
		a._cuChi = if math.random() < 0.15 then nil
			elseif dsCx and math.random() < 0.7 then dsCx[math.random(1, #dsCx)]
			else CU_CHI[math.random(1, #CU_CHI)]
		a._cuChiDen = os.clock() + 1.4 + math.random() * 1.0
	end
	a._cuChiW = math.clamp((a._cuChiW or 0) + (if a._cuChi and n > 0.3 then dt / 0.3 else -dt / 0.3), 0, 1)
	local cc = a._cuChi or {}
	local cw = a._cuChiW * n
	local tho = math.sin(t * 2 * math.pi / 3.4)
	-- NGƯỜI NGHE: mình không nói mà có người gần đang nói
	local s = if n < 0.3 then nguoiDangNoi(a) else nil
	local yawMuc, kieu = 0, nil
	if s then
		local than = a.model:FindFirstChild("UpperTorso") or a.model:FindFirstChild("Torso") or a.root
		local d = (than :: BasePart).CFrame:VectorToObjectSpace(s.head.Position - a.head.Position)
		if d.Magnitude > 0.5 then
			yawMuc = math.clamp(math.deg(math.atan2(-d.X, -d.Z)), -65, 65) -- dương = người nói ở bên trái
		end
		kieu = kieuPhanUng(s)
		a._ngheKieu = kieu
	end
	a._ngheW = math.clamp((a._ngheW or 0) + (if s then dt / 0.35 else -dt / 0.8), 0, 1)
	a._ngheYaw = (a._ngheYaw or 0) + (yawMuc - (a._ngheYaw or 0)) * math.min(1, dt * 5)
	local l = a._ngheW
	kieu = kieu or a._ngheKieu
	if l <= 0 then
		a._ngheKieu = nil
	end
	local yaw = a._ngheYaw * l
	-- gật gù khi nghe: nhịp ngắn ~1.5 giây/lần (x âm = cúi đầu)
	local gat = math.max(0, math.sin(t * 4.2)) ^ 6 * 7
	local ngheX, ngheLung, vaiZ = -gat, 2.5, 0 -- mặc định: hơi chồm về phía người nói
	if kieu == "gian" then
		ngheX, ngheLung, vaiZ = 3, -5, 6 -- giật lùi, rụt vai
	elseif kieu == "soc" then
		ngheX, ngheLung, vaiZ = 4, -6, 8
	elseif kieu == "cuoi" then
		ngheX, ngheLung = -gat * 0.6 + 3 * math.sin(t * 13) * (0.5 + 0.5 * math.sin(t * 1.7)), 2 + 2 * math.sin(t * 13)
	elseif kieu == "buon" then
		ngheX, ngheLung, vaiZ = -9, 3, -3 -- cúi đầu, vai chùng
	end
	local goc6 = {
		-- {x, y, z}: thở + đung đưa (to hơn trước để không đứng đơ); khi nói thêm gật gù / nghiêng đầu / chồm người;
		-- khi nghe: quay về người nói + phản ứng theo cảm xúc
		Neck = { -2.5 * tho + n * (4 * math.sin(t * 7.5) - 2) + l * ngheX,
			7 * math.sin(t * 0.45 + 1) * (1 - l) + n * 6 * math.sin(t * 1.1) + math.clamp(yaw * 0.42, -20, 20), -- mặt + mắt (tư thế mặt) quay nốt phần còn lại
			n * 6 * math.sin(t * 1.3 + 0.5) + l * 6 * math.sin(t * 0.7) },
		Waist = { 2.5 * tho + n * (3 + 1.2 * math.sin(t * 7.5)) + l * ngheLung,
			4 * math.sin(t * 0.6) * (1 - l) + n * 4 * math.sin(t * 0.9 + 2) + math.clamp(yaw * 0.16, -9, 9),
			2.5 * math.sin(t * 0.5 + 0.7) },
		LeftShoulder = { 3 * tho, 0, -7 - 2.5 * tho - l * vaiZ },
		RightShoulder = { 3 * tho, 0, 7 + 2.5 * tho + l * vaiZ },
		LeftElbow = { 10 + 3 * tho, 0, 0 },
		RightElbow = { 10 + 3 * tho, 0, 0 },
	}
	a._songViet = a._songViet or {}
	for _, ten in KHOP_SONG do
		local j = k[ten]
		local v = goc6[ten]
		if j and v then
			local c = cc[ten]
			local x, y, z = v[1], v[2], v[3]
			if c then
				x, y, z = x + (c[1] - x) * cw, y + (c[2] - y) * cw, z + (c[3] - z) * cw
			end
			local cf = gocKhop(j, x * w, y * w, z * w)
			j.o[j.p] = cf
			a._songViet[ten] = cf
		end
	end
end
local songChay = false
local function batSong()
	if songChay then
		return
	end
	songChay = true
	RunService.Heartbeat:Connect(function(dt)
		if not C or not C.dienVien then
			return
		end
		for _, a in C.dienVien do
			if type(a) == "table" and a.root then
				if a._songPha == nil then
					a._songPha = math.random() * 10 -- mỗi người thở lệch nhịp nhau
				end
				local ok = pcall(songBuoc, a, dt)
				if not ok then
					a._songViet = nil
				end
			end
		end
	end)
end

-- chuỗi dáng: { {dáng, thời gian}, ... } lặp n lần
local function chuoi(a, ds, lap: number?)
	for _ = 1, lap or 1 do
		for _, b in ds do
			dang(a, b[1], b[2])
			cho(b[2])
		end
	end
end

---------------------------------------------------------------- thân người (di chuyển gốc)
local function goc(a): CFrame
	local p = a.root.Position
	local lv = if a._haThap and a._huong then a._huong else phang(a.root.CFrame.LookVector)
	if lv.Magnitude < 0.01 then
		lv = Vector3.new(0, 0, -1)
	end
	local y = M.matDat(p) + a.caoGoc - (a.haXe or 0)
	local q = Vector3.new(p.X, y, p.Z)
	return CFrame.lookAt(q, q + lv)
end
local function datGoc(a, cf: CFrame, tg: number, kieu: Enum.EasingStyle?, huong: Enum.EasingDirection?)
	local x = tw(a.root, { CFrame = cf }, tg, kieu, huong)
	return x
end
-- bật lên rồi rơi xuống: có lấy đà (nhún xuống) trước khi bật và nhún đỡ khi tiếp đất (kiểu hoạt hình)
local function bat(a, cao: number, tg: number)
	local g = goc(a)
	local nhun = math.min(0.35, cao * 0.12)
	datGoc(a, g - Vector3.new(0, nhun, 0), 0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	cho(0.06)
	datGoc(a, g + Vector3.new(0, cao, 0), tg / 2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	cho(tg / 2)
	datGoc(a, g, tg / 2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	cho(tg / 2)
	datGoc(a, g - Vector3.new(0, nhun * 0.7, 0), 0.05, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	cho(0.05)
	datGoc(a, g, 0.1, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	cho(0.1)
end
-- xoay quanh trục đứng (độ), có thể nhún lên
local function xoay(a, doQuay: number, tg: number, cao: number?)
	local g = goc(a)
	local bd = os.clock()
	while true do
		local k = math.min((os.clock() - bd) / tg, 1)
		local y = if cao then math.sin(k * math.pi) * cao else 0
		a.root.CFrame = g * CFrame.Angles(0, math.rad(doQuay * k), 0) + Vector3.new(0, y, 0)
		if k >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
end
-- lộn nhào quanh trục ngang
local function lon(a, doQuay: number, tg: number, cao: number)
	local g = goc(a)
	local bd = os.clock()
	while true do
		local k = math.min((os.clock() - bd) / tg, 1)
		a.root.CFrame = (g + Vector3.new(0, math.sin(k * math.pi) * cao, 0)) * CFrame.Angles(math.rad(doQuay * k), 0, 0)
		if k >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
	a.root.CFrame = g
end
-- rung người tại chỗ
local function rung(a, bienDo: number, tg: number)
	local g = goc(a)
	local bd = os.clock()
	while os.clock() - bd < tg do
		a.root.CFrame = g * CFrame.new(math.random(-10, 10) / 10 * bienDo, 0, math.random(-10, 10) / 10 * bienDo * 0.5)
		RunService.Heartbeat:Wait()
	end
	a.root.CFrame = g
end
-- lắc lư (nghiêng trái phải)
local function lacLu(a, doNghieng: number, chuKy: number, lap: number)
	local g = goc(a)
	for _ = 1, lap do
		datGoc(a, g * CFrame.Angles(0, 0, math.rad(doNghieng)), chuKy / 2)
		cho(chuKy / 2)
		datGoc(a, g * CFrame.Angles(0, 0, math.rad(-doNghieng)), chuKy / 2)
		cho(chuKy / 2)
	end
	datGoc(a, g, 0.15)
	cho(0.15)
end
-- hạ thấp người (ngồi, quỳ) và giữ nguyên tới hành động sau
local function haThap(a, sau: number, tg: number, nghieng: CFrame?)
	local g = goc(a)
	a._huong = g.LookVector
	a._haThap = true
	datGoc(a, g * (nghieng or CFrame.new()) - Vector3.new(0, sau, 0), tg, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	cho(tg)
end
-- nằm (ngửa: mặt lên trời, sấp: úp mặt)
-- hướng ngã không đè lên người khác: đầu ngã về phía nào cũng phải trống ít nhất 3 stud
local function huongNgaTrong(a, g: CFrame, ngua: boolean): CFrame
	local tot, xaNhat = nil, -1
	for i = 0, 7 do
		local look = CFrame.Angles(0, i * math.pi / 4, 0):VectorToWorldSpace(g.LookVector)
		local dau = if ngua then -look else look
		local gan = math.huge
		for _, b in C.danhSach do
			if b ~= a and b.coMat and not b._an and b.root then
				for _, k in { 1.2, 2.4, 3.6 } do
					gan = math.min(gan, phang(b.root.Position - (g.Position + dau * k)).Magnitude)
				end
			end
		end
		if i == 0 and gan >= 3 then
			return g
		end
		if gan > xaNhat then
			xaNhat, tot = gan, look
		end
	end
	return CFrame.lookAt(g.Position, g.Position + phang(tot))
end
local function nam(a, ngua: boolean, tg: number)
	local g = huongNgaTrong(a, goc(a), ngua)
	local y = M.matDat(g.Position) + 0.75
	a._huong = g.LookVector
	a._haThap = true
	a.trangThai = "nam"
	local q = Vector3.new(g.X, y, g.Z)
	local dichCF = CFrame.new(q) * (g - g.Position) * CFrame.Angles(math.rad(if ngua then 90 else -90), 0, 0)
	-- đo trước (trong cùng khung hình, không hiện ra) xem nằm ở tư thế đó thì bộ phận nào thấp nhất
	-- (đầu to, tay chân dang): nâng/hạ đích cho thân vừa chạm đất ngay từ lúc ngã, không lún rồi mới bật lên
	local cfCu = a.root.CFrame
	a.root.CFrame = dichCF
	local thap = M.dayThan(a)
	a.root.CFrame = cfCu
	if thap < math.huge then
		local lech = (y - 0.75 + 0.05) - thap
		if math.abs(lech) < 5 then
			dichCF += Vector3.new(0, lech, 0)
		end
	end
	M.chuyenSatDat(a, dichCF, tg)
	-- tư thế tay chân lúc ngã khác nhau: chỉnh cho thân vừa chạm đất, không lún sàn
	M.satDat(a, 0.08)
end
-- bước theo hướng mặt (âm = lùi), không xuyên vật
local function buoc(a, kc: number, tg: number)
	local g = goc(a)
	local dich = g.Position + g.LookVector * kc
	local duong = M.timDuong(a, a.root.Position, dich)
	local cuoi = duong[#duong]
	datGoc(a, CFrame.lookAt(cuoi, cuoi + g.LookVector), tg, Enum.EasingStyle.Quad)
	cho(tg)
end
local function quayVe(a, diem: Vector3)
	local p = a.root.Position
	local d = phang(diem - p)
	if d.Magnitude > 0.05 then
		tw(a.root, { CFrame = CFrame.lookAt(p, p + d) }, 0.25)
		cho(0.25)
	end
end

---------------------------------------------------------------- hiệu ứng
local function nhan(cha: Instance, chu: string, co: number, mau: Color3?): (BillboardGui, TextLabel)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(co, co)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = chu
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.TextColor3 = mau or Color3.new(1, 1, 1)
	local s = Instance.new("UIStroke")
	s.Thickness = 2
	s.Transparency = if mau then 0 else 1
	s.Parent = t
	t.Parent = bb
	bb.Parent = cha
	return bb, t
end
local function diemAo(pos: Vector3): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Position = pos
	p.Parent = workspace
	return p
end
-- kiểu: len (bay lên), roi (rơi xuống), phun (toả ra), vong (bay quanh đầu), dung (đứng trên đầu)
local function bay(a, chu: string, so: number, kieu: string, tg: number?, co: number?, mau: Color3?)
	local thoi = tg or 1.4
	for i = 1, so do
		task.spawn(function()
			local dau = a.head.Position
			if kieu == "vong" then
				local p = diemAo(dau)
				local _, t = nhan(p, chu, co or 34, mau)
				local bd, pha = os.clock(), i / so * math.pi * 2
				while os.clock() - bd < thoi and a.head.Parent do
					local g = pha + (os.clock() - bd) * 6
					p.Position = a.head.Position + Vector3.new(math.cos(g) * 1.3, 1.1, math.sin(g) * 1.3)
					RunService.Heartbeat:Wait()
				end
				t.TextTransparency = 1
				p:Destroy()
				return
			end
			local tu, den
			if kieu == "roi" then
				tu = dau + Vector3.new((if i % 2 == 0 then 0.35 else -0.35), 0.1, -0.5)
				den = tu + Vector3.new(math.random(-3, 3) / 10, -2.4, -0.3)
			elseif kieu == "phun" then
				tu = dau + Vector3.new(0, 0.8, 0)
				local g = math.random() * math.pi * 2
				den = tu + Vector3.new(math.cos(g) * 3, math.random(10, 35) / 10, math.sin(g) * 3)
			elseif kieu == "dung" then
				tu = dau + Vector3.new(0, 2.2, 0)
				den = tu + Vector3.new(0, 0.5, 0)
			else
				tu = dau + Vector3.new(math.random(-12, 12) / 10, 0.8, math.random(-5, 5) / 10)
				den = tu + Vector3.new(math.random(-8, 8) / 10, 3, 0)
			end
			local p = diemAo(tu)
			local _, t = nhan(p, chu, co or 34, mau)
			tw(p, { Position = den }, thoi, if kieu == "roi" then Enum.EasingStyle.Quad else Enum.EasingStyle.Sine,
				if kieu == "roi" then Enum.EasingDirection.In else Enum.EasingDirection.Out)
			task.delay(thoi * 0.6, function()
				tw(t, { TextTransparency = 1 }, thoi * 0.4)
			end)
			task.delay(thoi + 0.05, function()
				p:Destroy()
			end)
		end)
		task.wait(if kieu == "vong" then 0 else math.min(0.15, thoi / math.max(so, 1)))
	end
end
local function chu(a, noiDung: string, mau: Color3?, co: number?)
	C.chuBay(a.head.Position + Vector3.new(0, 2.2, 0), noiDung, mau or Color3.fromRGB(255, 220, 60), co or 220)
end
local function mat(a, bieuCam: string)
	pcall(C.KhuonMat.dat, a.head, bieuCam)
	pcall(a.head.SetAttribute, a.head, "MatLenhLuc", os.clock()) -- mặt theo hành động: phản ứng nghe không đè
end
local function hieuUngAnh(a, mau: Color3, tg: number)
	local l = Instance.new("PointLight")
	l.Color = mau
	l.Range = 14
	l.Brightness = 0
	l.Parent = a.root
	tw(l, { Brightness = 4 }, tg * 0.3)
	task.delay(tg * 0.7, function()
		tw(l, { Brightness = 0 }, tg * 0.3)
	end)
	task.delay(tg + 0.1, function()
		l:Destroy()
	end)
end
local function anHien(a, hien: boolean, tg: number)
	for _, p in a.model:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
			tw(p, { LocalTransparencyModifier = if hien then 0 else 1 }, tg)
		elseif p:IsA("Decal") or p:IsA("Texture") then
			tw(p, { LocalTransparencyModifier = if hien then 0 else 1 }, tg) -- mặt biến mất cùng thân
		elseif p:IsA("SurfaceGui") or p:IsA("BillboardGui") then
			if p.Name ~= "BongThoai" then
				task.delay(if hien then 0 else tg * 0.8, function()
					p.Enabled = hien
				end)
			end
		end
	end
	cho(tg)
end
local function mayMua(a, tg: number)
	local m = Instance.new("Model")
	m.Name = "MayMuaDau"
	local parts = {}
	for i = -1, 1 do
		local b = Instance.new("Part")
		b.Shape = Enum.PartType.Ball
		b.Anchored, b.CanCollide, b.CanQuery = true, false, false
		b.Size = Vector3.one * (if i == 0 then 2.2 else 1.6)
		b.Color = Color3.fromRGB(110, 115, 130)
		b.Material = Enum.Material.SmoothPlastic
		b.Parent = m
		table.insert(parts, { b, Vector3.new(i * 1.1, if i == 0 then 0.3 else 0, 0) })
	end
	m.Parent = workspace
	local bd = os.clock()
	task.spawn(function()
		while os.clock() - bd < tg do
			bay(a, "💧", 1, "roi", 0.7, 20)
			task.wait(0.18)
		end
	end)
	while os.clock() - bd < tg do
		local t = a.head.Position + Vector3.new(0, 3.2, 0)
		for _, x in parts do
			x[1].Position = t + x[2]
		end
		RunService.Heartbeat:Wait()
	end
	m:Destroy()
end

---------------------------------------------------------------- đối tượng (người / nơi chốn)
local function toiGan(a, b, kc: number?)
	if not b then
		return
	end
	local pa, pb = a.root.Position, b.root.Position
	if phang(pa - pb).Magnitude > (kc or 3.2) + 1.2 then
		pcall(C.diToi, a, b.ten, 9, "walk")
	end
	quayVe(a, b.root.Position)
end

---------------------------------------------------------------- DÁNG CÓ SẴN
local D = {
	tayLen = { vt = { 170, 0, 0 }, vp = { 170, 0, 0 } },
	tayV = { vt = { 0, 0, -145 }, vp = { 0, 0, 145 } },
	tayVCao = { vt = { 20, 0, -160 }, vp = { 20, 0, 160 } },
	tayDang = { vt = { 0, 0, -88 }, vp = { 0, 0, 88 } },
	tayTruoc = { vt = { 85, 0, 0 }, vp = { 85, 0, 0 } },
	voTayMo = { vt = { 75, 0, 35 }, vp = { 75, 0, -35 }, kt = { 30 }, kp = { 30 } },
	voTayGap = { vt = { 80, 0, 8 }, vp = { 80, 0, -8 }, kt = { 30 }, kp = { 30 } },
	omMat = { vt = { 115, 0, 28 }, vp = { 115, 0, -28 }, kt = { 95 }, kp = { 95 }, dau = { -20 } },
	omDau = { vt = { 150, 0, -40 }, vp = { 150, 0, 40 }, kt = { 110 }, kp = { 110 }, dau = { -15 } },
	omBung = { vt = { 50, 0, 25 }, vp = { 50, 0, -25 }, kt = { 60 }, kp = { 60 }, lung = { -30 } },
	chongCam = { vp = { 70, 0, -25 }, kp = { 125 }, dau = { 5, 0, 10 } },
	gaiCam = { vp = { 75, 0, -30 }, kp = { 120 }, dau = { 8 } },
	chiTroi = { vp = { 175, 0, 0 } },
	chiTruoc = { vp = { 90, 0, 0 } },
	chao = { lung = { -45 }, dau = { -15 }, vt = { 10 }, vp = { 10 } },
	chaoSau = { lung = { -70 }, dau = { -20 }, vt = { 15 }, vp = { 15 } },
	chapTay = { vt = { 60, 0, 30 }, vp = { 60, 0, -30 }, kt = { 70 }, kp = { 70 } },
	nghiemTrang = { vt = { 0, 0, -4 }, vp = { 0, 0, 4 } },
	chaoQuanDoi = { vp = { 95, 0, 55 }, kp = { 120 }, dau = { 5 } },
	ngonCai = { vp = { 80, 0, 0 }, kp = { 70 } },
	damLen = { vp = { 175, 0, 5 }, kp = { 0 } },
	nanhVai = { vt = { 0, 0, -30 }, vp = { 0, 0, 30 }, kt = { 60 }, kp = { 60 }, dau = { 0, 0, 0 } },
	ngoi = { ht = { 88 }, hp = { 88 }, vt = { 15, 0, -15 }, vp = { 15, 0, 15 } },
	ngoiXepBang = { ht = { 85, 0, -35 }, hp = { 85, 0, 35 }, gt = { -100 }, gp = { -100 }, vt = { 20 }, vp = { 20 } },
	omGoi = { ht = { 120 }, hp = { 120 }, gt = { -120 }, gp = { -120 }, vt = { 60, 0, 20 }, vp = { 60, 0, -20 }, kt = { 40 }, kp = { 40 }, dau = { -20 } },
	quy = { gt = { -90 }, gp = { -90 }, vt = { 10 }, vp = { 10 } },
	ngoiXom = { ht = { 95 }, hp = { 95 }, gt = { -125 }, gp = { -125 }, lung = { 15 }, vt = { 40 }, vp = { 40 } },
	nap = { ht = { 70 }, hp = { 70 }, gt = { -110 }, gp = { -110 }, lung = { -25 }, vt = { 110, 0, -30 }, vp = { 110, 0, 30 }, kt = { 100 }, kp = { 100 } },
	cuiBuon = { dau = { -30 }, vt = { 0, 0, 3 }, vp = { 0, 0, -3 }, lung = { -12 } },
	ngaNguoc = { lung = { 20 }, dau = { 20 }, vt = { 30, 0, -40 }, vp = { 30, 0, 40 } },
	daChan = { hp = { 80 }, gp = { 0 }, vt = { 30, 0, -40 }, vp = { -30, 0, 30 } },
	gapChan = { hp = { 60 }, gp = { -90 } },
	loCo = { ht = { 30 }, gt = { -100 }, vt = { 0, 0, -50 }, vp = { 0, 0, 50 } },
	duoiTay = { vt = { 170, 0, -20 }, vp = { 170, 0, 20 }, lung = { 12 } },
	vuonVai = { vt = { 175, 0, -10 }, vp = { 175, 0, 10 }, lung = { 15 }, dau = { 15 } },
	hatXiLui = { lung = { 18 }, dau = { 25 }, vt = { 30 }, vp = { 30 } },
	hatXiToi = { lung = { -40 }, dau = { -20 }, vt = { 50 }, vp = { 50 } },
	dauTay = { vt = { 90, 0, 30 }, vp = { 90, 0, -30 }, kt = { 110 }, kp = { 110 } },
	dam1 = { vp = { 90, 0, -10 }, vt = { 60, 0, 20 }, kt = { 110 }, lung = { 0, 25, 0 } },
	dam2 = { vt = { 90, 0, 10 }, vp = { 60, 0, -20 }, kp = { 110 }, lung = { 0, -25, 0 } },
	khoiDong1 = { vt = { 0, 0, -88 }, vp = { 0, 0, 88 }, lung = { 0, 30, 0 } },
	khoiDong2 = { vt = { 0, 0, -88 }, vp = { 0, 0, 88 }, lung = { 0, -30, 0 } },
	robot1 = { vp = { 90, 0, 0 }, kp = { 90 }, vt = { 0, 0, -10 }, dau = { 0, 30, 0 } },
	robot2 = { vt = { 90, 0, 0 }, kt = { 90 }, vp = { 0, 0, 10 }, dau = { 0, -30, 0 } },
	disco1 = { vp = { 160, 0, 30 }, vt = { 20, 0, -10 }, lung = { 0, 0, 10 } },
	disco2 = { vp = { 30, 0, -30 }, vt = { 20, 0, -10 }, lung = { 0, 0, -10 }, ht = { 0, 0, -10 } },
	hiphop1 = { vt = { 60, 0, -40 }, vp = { 60, 0, 40 }, kt = { 70 }, kp = { 70 }, lung = { -10 }, ht = { 25 }, hp = { 25 }, gt = { -35 }, gp = { -35 } },
	hiphop2 = { vt = { 30, 0, -70 }, vp = { 30, 0, 70 }, kt = { 20 }, kp = { 20 }, lung = { 5 }, dau = { 10 } },
	balet = { vt = { 160, 0, -20 }, vp = { 160, 0, 20 }, kt = { 30 }, kp = { 30 }, ht = { 0, 0, -20 }, gt = { -60 } },
	vayGoi = { vp = { 80, 0, 0 }, kp = { 0 }, tp = { 60 } },
	vayGoi2 = { vp = { 80, 0, 0 }, kp = { 70 }, tp = { -20 } },
	tayLoa = { vt = { 110, 0, 25 }, vp = { 110, 0, -25 }, kt = { 110 }, kp = { 110 }, dau = { 15 } },
	nghiengTai = { dau = { 0, 0, 20 }, vp = { 120, 0, -20 }, kp = { 120 }, lung = { 0, 0, 10 } },
	dayToi = { vt = { 90, 0, 10 }, vp = { 90, 0, -10 }, lung = { -15 } },
	keo = { vt = { 70 }, vp = { 70 }, lung = { 20 } },
	omNguoi = { vt = { 80, 0, 35 }, vp = { 80, 0, -35 }, kt = { 60 }, kp = { 60 } },
	dapTay = { vp = { 165, 0, 10 } },
	batTay = { vp = { 55, 0, -5 }, kp = { 15 } },
	voVai = { vp = { 100, 0, -15 }, kp = { 15 } },
	thiTham = { vp = { 110, 0, -20 }, kp = { 120 }, lung = { -12, 0, 10 }, dau = { 0, 0, 15 } },
	nhinQuanh1 = { dau = { 0, 55, 0 } },
	nhinQuanh2 = { dau = { 0, -55, 0 } },
	duiMat1 = { vp = { 120, 0, -30 }, kp = { 110 }, vt = { 120, 0, 30 }, kt = { 110 } },
	duiMat2 = { vp = { 112, 0, -22 }, kp = { 118 }, vt = { 112, 0, 22 }, kt = { 118 } },
	tayChongHong = { vt = { 0, 0, -30 }, vp = { 0, 0, 30 }, kt = { 60 }, kp = { 60 } },
	vungTay1 = { vt = { 120, 0, -60 }, vp = { 40, 0, 70 } },
	vungTay2 = { vt = { 40, 0, -70 }, vp = { 120, 0, 60 } },
	daiTay = { vt = { 0, 0, -88 }, vp = { 0, 0, 88 }, kt = { 0, 0, 0 } },
	luoiTreu = { vt = { 150, 0, -70 }, vp = { 150, 0, 70 }, kt = { 120 }, kp = { 120 }, tt = { 0, 0, 0 } },
	mua1 = { vt = { 140, 0, -50 }, vp = { 30, 0, 60 }, lung = { 0, 0, 12 } },
	mua2 = { vt = { 30, 0, -60 }, vp = { 140, 0, 50 }, lung = { 0, 0, -12 } },
	chongDay1 = { vt = { 0 }, vp = { 0 } },
	choiDan = { vt = { 60, 0, 40 }, vp = { 40, 0, -30 }, kt = { 90 }, kp = { 60 } },
	cheMieng = { vp = { 105, 0, -35 }, kp = { 120 } },
	giuMu = { vp = { 160, 0, -20 }, kp = { 100 } },
	soNguoi = { vt = { 70, 0, 25 }, vp = { 70, 0, -25 }, kt = { 120 }, kp = { 120 }, lung = { -10 }, ht = { 15 }, hp = { 15 }, gt = { -25 }, gp = { -25 } },
	hetHon = { vt = { 60, 0, -50 }, vp = { 60, 0, 50 }, kt = { 30 }, kp = { 30 }, lung = { 15 }, dau = { 15 } },
}
M.DANG = D

---------------------------------------------------------------- XE ĐIỆN MINI
-- Xe tạo trên máy người xem, chạy theo HumanoidRootPart của người lái: mọi lệnh di chuyển cũ
-- (chạy tới / đi tới ...) tự thành lái xe. Màu và số xe lấy từ mô tả bối cảnh (module XeCo do tool ghi).
D.lai = { ht = { 88 }, hp = { 88 }, gt = { -15 }, gp = { -15 }, vt = { 62, 0, 10 }, vp = { 62, 0, -10 }, kt = { 28 }, kp = { 28 } }
local MAU_XE = { Color3.fromRGB(40, 110, 230), Color3.fromRGB(245, 130, 30), Color3.fromRGB(220, 45, 45), Color3.fromRGB(60, 170, 70),
	Color3.fromRGB(150, 80, 200), Color3.fromRGB(240, 200, 40) }
local XE_CO: any = nil -- { [khongDau tên cảnh] = { {ai, mau={r,g,b}, mau2, so, ngoi} } }
local function docXeCo()
	if XE_CO == nil then
		XE_CO = {}
		local m = script.Parent and script.Parent:FindFirstChild("XeCo")
		if m and m:IsA("ModuleScript") then
			local ok, t = pcall(require, m:Clone())
			if ok and type(t) == "table" then
				XE_CO = t
			end
		end
	end
	return XE_CO
end
local function thuMucXe(): Folder
	local f = workspace:FindFirstChild("XeChay")
	if not f then
		f = Instance.new("Folder")
		f.Name = "XeChay"
		f.Parent = workspace
	end
	return f :: Folder
end

-- dựng xe: gốc = mặt đất giữa xe, mũi xe hướng -Z
local function taoXe(mau: Color3, mau2: Color3?, so: string?)
	local model = Instance.new("Model")
	model.Name = "Xe"
	local phan = {}
	local banh = {}
	local function khoi(ten, size, cf, mauP, vatLieu, hinh)
		local p = Instance.new("Part")
		p.Name = ten
		p.Anchored, p.CanCollide, p.CanTouch = true, false, false
		p.CanQuery = true
		p.Size = size
		p.Color = mauP
		p.Material = vatLieu or Enum.Material.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if hinh then
			p.Shape = hinh
		end
		p.Parent = model
		table.insert(phan, { p = p, o = cf })
		return p
	end
	local den = Color3.fromRGB(35, 35, 40)
	local sang = mau:Lerp(Color3.new(1, 1, 1), 0.25)
	khoi("Than", Vector3.new(3.0, 0.7, 4.6), CFrame.new(0, 0.75, 0), mau)
	khoi("Mui", Vector3.new(2.6, 0.55, 1.4), CFrame.new(0, 1.2, -1.55), sang)
	khoi("Soc", Vector3.new(0.5, 0.06, 4.0), CFrame.new(0, 1.13, 0.1), mau2 or Color3.new(1, 1, 1))
	khoi("CanTruoc", Vector3.new(3.3, 0.45, 0.35), CFrame.new(0, 0.55, -2.45), den)
	khoi("CanSau", Vector3.new(3.3, 0.45, 0.35), CFrame.new(0, 0.55, 2.45), den)
	khoi("DemNgoi", Vector3.new(1.9, 0.3, 1.5), CFrame.new(0, 1.2, 0.75), Color3.fromRGB(50, 50, 55))
	khoi("TuaLung", Vector3.new(1.9, 1.5, 0.3), CFrame.new(0, 1.85, 1.55) * CFrame.Angles(math.rad(-12), 0, 0), Color3.fromRGB(50, 50, 55))
	khoi("CotLai", Vector3.new(0.2, 1.1, 0.2), CFrame.new(0, 1.65, -0.95) * CFrame.Angles(math.rad(-35), 0, 0), den)
	khoi("VoLang", Vector3.new(0.15, 1.1, 1.1), CFrame.new(0, 2.15, -1.25) * CFrame.Angles(math.rad(55), 0, 0) * CFrame.Angles(0, 0, math.rad(90)), den, nil, Enum.PartType.Cylinder)
	for _, x in { -1, 1 } do
		khoi("DenTruoc", Vector3.new(0.5, 0.5, 0.5), CFrame.new(x * 1.0, 0.95, -2.3), Color3.fromRGB(255, 250, 200), Enum.Material.Neon, Enum.PartType.Ball)
		khoi("DenSau", Vector3.new(0.5, 0.3, 0.12), CFrame.new(x * 1.05, 0.95, 2.32), Color3.fromRGB(230, 30, 30), Enum.Material.Neon)
		khoi("Guong", Vector3.new(0.35, 0.25, 0.1), CFrame.new(x * 1.45, 1.6, -0.9), Color3.fromRGB(200, 220, 240), Enum.Material.Glass)
		for _, z in { -1, 1 } do
			local o = CFrame.new(x * 1.6, 0.55, z * 1.6)
			local b = khoi("Banh", Vector3.new(0.6, 1.1, 1.1), o, den, nil, Enum.PartType.Cylinder)
			table.insert(banh, { p = b, o = o })
			khoi("Mam", Vector3.new(0.62, 0.5, 0.5), o, Color3.fromRGB(200, 200, 205), Enum.Material.Metal, Enum.PartType.Cylinder)
		end
	end
	if so and so ~= "" then
		-- biển số trước và số hai bên sườn
		local bien = khoi("BienSo", Vector3.new(1.2, 0.5, 0.08), CFrame.new(0, 0.55, -2.65), Color3.new(1, 1, 1))
		local function chuSo(p: BasePart, mat: Enum.NormalId, mauChu: Color3)
			local g = Instance.new("SurfaceGui")
			g.Face = mat
			g.LightInfluence = 0
			g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			g.PixelsPerStud = 60
			local t = Instance.new("TextLabel")
			t.BackgroundTransparency = 1
			t.Size = UDim2.fromScale(1, 1)
			t.Text = so
			t.TextScaled = true
			t.Font = Enum.Font.FredokaOne
			t.TextColor3 = mauChu
			t.Parent = g
			g.Parent = p
		end
		chuSo(bien, Enum.NormalId.Front, Color3.new(0.1, 0.1, 0.1))
		local tr = khoi("SoTrai", Vector3.new(0.05, 0.6, 1.4), CFrame.new(-1.53, 0.8, 0.2), Color3.new(1, 1, 1))
		local ph = khoi("SoPhai", Vector3.new(0.05, 0.6, 1.4), CFrame.new(1.53, 0.8, 0.2), Color3.new(1, 1, 1))
		chuSo(tr, Enum.NormalId.Left, mau)
		chuSo(ph, Enum.NormalId.Right, mau)
	end
	model.Parent = thuMucXe()
	local xe = { model = model, phan = phan, banh = banh, goc = 0, nghieng = 0, cf = CFrame.new() }
	function xe.dat(cf: CFrame)
		xe.cf = cf
		local than = cf * CFrame.Angles(math.rad(xe.nghieng), 0, 0)
		local ds, vt = {}, {}
		for _, x in phan do
			if x.p.Name ~= "Banh" then
				table.insert(ds, x.p)
				table.insert(vt, than * x.o)
			end
		end
		for _, x in banh do
			table.insert(ds, x.p)
			table.insert(vt, than * x.o * CFrame.Angles(xe.goc, 0, 0))
		end
		workspace:BulkMoveTo(ds, vt, Enum.BulkMoveMode.FireCFrameChanged)
	end
	return xe
end

-- vị trí rễ (HumanoidRootPart) khi ngồi trong xe so với gốc xe
local function choNgoi(a): CFrame
	return CFrame.new(0, a.caoGoc - (a.haXe or 0), 0.55)
end
local function haXe(a): number
	return math.max(a.caoGoc * 0.55 - 1.05, 0.3)
end
-- xe bám theo người lái mỗi khung hình, bánh quay theo quãng đường
local function bamTheo(a)
	local xe = a.xe
	if xe.ketNoi then
		xe.ketNoi:Disconnect()
	end
	local truoc = xe.cf.Position
	xe.ketNoi = RunService.Heartbeat:Connect(function()
		if not a.trenXe or not xe.model.Parent then
			xe.ketNoi:Disconnect()
			xe.ketNoi = nil
			return
		end
		local cf = a.root.CFrame * choNgoi(a):Inverse()
		local di = cf.Position - truoc
		if di.Magnitude > 0.001 then
			local tien = di:Dot(cf.LookVector)
			xe.goc = (xe.goc - tien / 0.55) % (math.pi * 2)
		end
		truoc = cf.Position
		xe.dat(cf)
	end)
end

local function mauXeCua(a)
	local i = 1
	for j, b in C.danhSach do
		if b == a then
			i = j
		end
	end
	return MAU_XE[(i - 1) % #MAU_XE + 1]
end

-- ngồi vào xe (ngay: không nhảy, dùng khi vào cảnh)
local function ngoiVao(a, ngay: boolean?)
	local xe = a.xe
	a.haXe = haXe(a)
	a._haThap = false
	local dich = xe.cf * choNgoi(a)
	dang(a, D.lai, if ngay then 0.01 else 0.25)
	if ngay then
		a.root.CFrame = dich
	else
		-- nhảy vòng cung vào ghế
		local tu = a.root.CFrame
		local bd = os.clock()
		while true do
			local k = math.min((os.clock() - bd) / 0.45, 1)
			a.root.CFrame = tu:Lerp(dich, k) + Vector3.new(0, math.sin(k * math.pi) * 1.8, 0)
			if k >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
	end
	a.trenXe = true
	pcall(C.nen, a, "idle")
	bamTheo(a)
end

function M.lenXe(a, ngay: boolean?, thongSo: any?)
	if a.trenXe then
		return
	end
	M.datLai(a)
	if not a.xe or not a.xe.model.Parent then
		-- xe mới đỗ ngay bên phải người
		local ts = thongSo
		if not ts then
			for _, x in docXeCo()[M._canh or ""] or {} do
				if C.dienVien[x.ai] == a then
					ts = x
				end
			end
		end
		ts = ts or {}
		local mau = if ts.mau then Color3.fromRGB(ts.mau[1], ts.mau[2], ts.mau[3]) else mauXeCua(a)
		local mau2 = if ts.mau2 then Color3.fromRGB(ts.mau2[1], ts.mau2[2], ts.mau2[3]) else nil
		a.xe = taoXe(mau, mau2, ts.so)
		local g = goc(a)
		local san = M.matDat(g.Position)
		local o = if ngay then Vector3.zero else g.RightVector * 3.6
		local p = Vector3.new(g.X, san, g.Z) + o
		a.xe.dat(CFrame.lookAt(p, p + g.LookVector))
		if not ngay then
			pcall(C.khoi, p + Vector3.new(0, 0.5, 0))
		end
	elseif not ngay then
		-- đi tới cạnh xe đang đỗ
		local ben = a.xe.cf * CFrame.new(-3, 0, 0.5)
		if phang(ben.Position - a.root.Position).Magnitude > 1.2 then
			pcall(C.diChuyen, a, ben.Position, 9, "walk")
		end
	end
	ngoiVao(a, ngay)
end

function M.xuongXe(a, ngay: boolean?)
	if not a.trenXe then
		return
	end
	a.trenXe = false
	local xe = a.xe
	if xe.ketNoi then
		xe.ketNoi:Disconnect()
		xe.ketNoi = nil
	end
	a.haXe = nil
	local ben = xe.cf * CFrame.new(-3.1, 0, 0.5)
	local san = M.matDat(ben.Position + Vector3.new(0, 2, 0))
	local dung = Vector3.new(ben.X, san + a.caoGoc, ben.Z)
	local dich = CFrame.lookAt(dung, dung + xe.cf.LookVector)
	dang(a, nil, 0.2)
	if ngay then
		a.root.CFrame = dich
		return
	end
	local tu = a.root.CFrame
	local bd = os.clock()
	while true do
		local k = math.min((os.clock() - bd) / 0.4, 1)
		a.root.CFrame = tu:Lerp(dich, k) + Vector3.new(0, math.sin(k * math.pi) * 1.5, 0)
		if k >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
end

-- vào cảnh mới: dọn xe cũ, ai "ngồi trên xe" theo mô tả bối cảnh thì lên xe ngay
function M.vaoCanh(khoaCanh: string)
	M._canh = khoaCanh
	for _, a in C.danhSach do
		if a.xe then
			a.trenXe = false
			if a.xe.ketNoi then
				a.xe.ketNoi:Disconnect()
			end
			a.xe.model:Destroy()
			a.xe = nil
		end
		a.haXe = nil
		a._haThap = false
		if a._coDang then
			dang(a, nil, 0.01)
		end
	end
	local ds = docXeCo()[khoaCanh]
	if not ds then
		return
	end
	for _, x in ds do
		local a = C.dienVien[x.ai]
		if a and a.coMat then
			if x.ngoi then
				M.lenXe(a, true, x)
			end
		end
	end
end

-- hiệu ứng xe
local function nghiengXe(xe, doNghieng: number, tg: number)
	local bd, tu = os.clock(), xe.nghieng
	while true do
		local k = math.min((os.clock() - bd) / tg, 1)
		xe.nghieng = tu + (doNghieng - tu) * k
		if not xe.ketNoi then
			xe.dat(xe.cf)
		end
		if k >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
end
local function nhayDen(xe, lan: number)
	for _ = 1, lan do
		for _, x in xe.phan do
			if x.p.Name == "DenTruoc" then
				x.p.Color = Color3.fromRGB(255, 255, 120)
				x.p.Size = Vector3.one * 0.75
			end
		end
		cho(0.12)
		for _, x in xe.phan do
			if x.p.Name == "DenTruoc" then
				x.p.Color = Color3.fromRGB(255, 250, 200)
				x.p.Size = Vector3.one * 0.5
			end
		end
		cho(0.12)
	end
end
local function khoiSauXe(xe, lan: number)
	task.spawn(function()
		for _ = 1, lan do
			local p = (xe.cf * CFrame.new(math.random(-10, 10) / 10, 0.4, 2.8)).Position
			pcall(C.khoi, p)
			task.wait(0.12)
		end
	end)
end
-- lái tới một nơi (dùng lại diToi của DaoDien: tự tránh vật cản)
local function laiToi(a, ten: string, toc: number)
	if not a.trenXe then
		M.lenXe(a)
	end
	pcall(C.diToi, a, ten, toc / 1.5, "idle") -- DaoDien nhân 1.5 khi đang trên xe
end

---------------------------------------------------------------- THƯ VIỆN HÀNH ĐỘNG
-- them({tên gọi...}, nhóm, đối tượng ("" | "Tên" | "nơi"), mô tả, hàm(a, dt), giữ dáng?)
local DS: { { ten: string, f: any, can: string, giu: boolean? } } = {}
local DANH_MUC = {}
local function them(goi: { string }, nhom: string, can: string, moTa: string, f: (any, any) -> (), giu: boolean?)
	for _, g in goi do
		table.insert(DS, { ten = g, f = f, can = can, giu = giu, nhom = nhom, goc1 = goi[1] })
	end
	table.insert(DANH_MUC, { goi = goi, nhom = nhom, can = can, mo_ta = moTa })
end
M.DANH_MUC = DANH_MUC

local VANG = Color3.fromRGB(255, 215, 60)
local DO = Color3.fromRGB(235, 60, 60)
local XANH = Color3.fromRGB(90, 190, 255)
local HONG = Color3.fromRGB(255, 120, 170)

-- ===== VUI MỪNG =====
them({ "nhảy cẫng", "nhảy cẫng lên", "nhảy cẫng vui sướng" }, "Vui mừng", "", "nhảy cẫng lên liên tục, hai tay giơ cao", function(a)
	mat(a, "cuoi")
	bay(a, "🎉", 4, "phun", 1.2, 34)
	for _ = 1, 3 do
		dang(a, D.tayVCao, 0.12)
		bat(a, 2.6, 0.42)
		dang(a, D.tayV, 0.1)
		cho(0.05)
	end
	chu(a, "YEAH!", VANG)
end)
them({ "vỗ tay" }, "Vui mừng", "", "vỗ tay liên tục", function(a)
	mat(a, "vui")
	for i = 1, 5 do
		dang(a, D.voTayMo, 0.1)
		cho(0.12)
		dang(a, D.voTayGap, 0.08)
		cho(0.1)
		if i % 2 == 1 then
			bay(a, "👏", 1, "len", 0.8, 28)
		end
	end
end)
them({ "vỗ tay ăn mừng", "vỗ tay nhảy" }, "Vui mừng", "", "vừa vỗ tay vừa nhún nhảy", function(a)
	mat(a, "cuoi")
	for _ = 1, 3 do
		dang(a, D.voTayMo, 0.08)
		task.spawn(bat, a, 1.4, 0.32)
		cho(0.14)
		dang(a, D.voTayGap, 0.08)
		cho(0.18)
	end
	bay(a, "👏", 3, "len", 1, 30)
end)
them({ "giơ hai tay", "giơ tay lên" }, "Vui mừng", "", "giơ hai tay lên cao và giữ", function(a)
	dang(a, D.tayLen, 0.25)
	cho(0.6)
end, true)
them({ "hoan hô", "tung hô" }, "Vui mừng", "", "giơ hai tay lên xuống hô hoan hô", function(a)
	mat(a, "cuoi")
	chu(a, "HOAN HÔ!", VANG)
	chuoi(a, { { D.tayVCao, 0.18 }, { D.tayDang, 0.18 } }, 3)
end)
them({ "xoay vòng", "xoay tròn" }, "Vui mừng", "", "xoay một vòng tại chỗ", function(a)
	dang(a, D.tayDang, 0.15)
	xoay(a, 360, 0.7)
end)
them({ "nhảy xoay", "nhảy xoay vòng" }, "Vui mừng", "", "bật nhảy và xoay 360 độ trên không", function(a)
	mat(a, "cuoi")
	dang(a, D.tayLen, 0.12)
	xoay(a, 360, 0.75, 3.2)
	chu(a, "WOW!", VANG)
end)
them({ "đấm tay lên trời", "giơ nắm đấm lên trời" }, "Vui mừng", "", "đấm tay lên trời ăn mừng", function(a)
	mat(a, "cuoi")
	for _ = 1, 2 do
		dang(a, D.damLen, 0.1)
		task.spawn(bat, a, 1.6, 0.35)
		cho(0.3)
		dang(a, D.ngonCai, 0.12)
		cho(0.12)
	end
	chu(a, "YES!", VANG)
end)
them({ "giơ ngón cái", "like" }, "Vui mừng", "", "giơ ngón cái khen", function(a)
	mat(a, "vui")
	dang(a, D.ngonCai, 0.2)
	bay(a, "👍", 1, "dung", 1.2, 46)
	cho(1)
end)
them({ "phấn khích", "phấn khởi" }, "Vui mừng", "", "nhún nhảy liên tục, mặt rạng rỡ", function(a)
	mat(a, "cuoi")
	bay(a, "✨", 5, "phun", 1, 30)
	for i = 1, 6 do
		dang(a, if i % 2 == 0 then D.tayV else D.voTayMo, 0.08)
		bat(a, 0.9, 0.2)
	end
	chu(a, "WOW!", VANG)
end)
them({ "lắc hông", "lắc lư" }, "Vui mừng", "", "lắc lư người theo nhạc", function(a)
	dang(a, D.tayChongHong, 0.2)
	bay(a, "🎵", 3, "len", 1.4, 30)
	lacLu(a, 12, 0.4, 3)
end)
them({ "nhảy lò cò" }, "Vui mừng", "", "co một chân nhảy lò cò", function(a)
	dang(a, D.loCo, 0.15)
	for _ = 1, 4 do
		bat(a, 1, 0.25)
	end
end)
them({ "bắn pháo hoa", "pháo hoa" }, "Vui mừng", "", "pháo hoa nổ trên đầu, cả người reo hò", function(a)
	mat(a, "cuoi")
	dang(a, D.chiTroi, 0.15)
	for _ = 1, 3 do
		bay(a, "🎆", 2, "phun", 1.3, 50)
		bay(a, "✨", 4, "phun", 1.1, 30)
		cho(0.35)
	end
	dang(a, D.tayVCao, 0.2)
	cho(0.4)
end)
them({ "tung hoa giấy", "rắc kim tuyến" }, "Vui mừng", "", "tung hoa giấy lên trời", function(a)
	mat(a, "cuoi")
	dang(a, D.tayVCao, 0.15)
	bay(a, "🎊", 8, "phun", 1.4, 30)
	cho(0.8)
end)
them({ "ăn mừng chiến thắng", "mừng chiến thắng" }, "Vui mừng", "", "nhảy cao, đấm tay lên trời, hô chiến thắng", function(a)
	mat(a, "cuoi")
	dang(a, D.damLen, 0.1)
	bat(a, 3, 0.5)
	bay(a, "🏆", 1, "dung", 1.4, 50)
	chu(a, "CHIẾN THẮNG!", VANG, 260)
	chuoi(a, { { D.tayVCao, 0.15 }, { D.tayV, 0.15 } }, 2)
end)

-- ===== BUỒN, KHÓC =====
them({ "khóc nức nở", "khóc to", "khóc hu hu" }, "Buồn", "", "ôm mặt khóc nức nở, nước mắt rơi", function(a)
	mat(a, "khoc")
	dang(a, D.omMat, 0.25)
	chu(a, "HU HU...", XANH)
	task.spawn(bay, a, "💧", 8, "roi", 0.8, 22)
	rung(a, 0.12, 1.6)
end)
them({ "ngồi khóc" }, "Buồn", "", "ngồi bệt xuống đất khóc", function(a)
	mat(a, "khoc")
	dang(a, D.omGoi, 0.3)
	haThap(a, a.caoGoc * 0.55, 0.35)
	task.spawn(bay, a, "💧", 8, "roi", 0.8, 22)
	rung(a, 0.08, 1.4)
end, true)
them({ "cúi đầu buồn", "buồn thiu", "ủ rũ" }, "Buồn", "", "cúi gằm mặt, vai rũ xuống", function(a)
	mat(a, "buon")
	dang(a, D.cuiBuon, 0.5)
	cho(1)
end, true)
them({ "thở dài" }, "Buồn", "", "thở dài thườn thượt", function(a)
	mat(a, "buon")
	dang(a, { vt = { 0, 0, -10 }, vp = { 0, 0, 10 }, dau = { 15 } }, 0.4)
	cho(0.4)
	chu(a, "HAIZZ...", Color3.fromRGB(200, 200, 210))
	dang(a, D.cuiBuon, 0.5)
	cho(0.6)
end)
them({ "ôm gối" }, "Buồn", "", "ngồi ôm gối buồn bã", function(a)
	mat(a, "buon")
	dang(a, D.omGoi, 0.35)
	haThap(a, a.caoGoc * 0.55, 0.4)
	cho(0.6)
end, true)
them({ "quỳ gối", "quỳ xuống" }, "Buồn", "", "quỳ hai gối xuống đất", function(a)
	dang(a, D.quy, 0.3)
	haThap(a, a.caoGoc * 0.38, 0.35)
	cho(0.4)
end, true)
them({ "lau nước mắt" }, "Buồn", "", "đưa tay lau nước mắt", function(a)
	mat(a, "khoc")
	chuoi(a, { { D.duiMat1, 0.25 }, { D.duiMat2, 0.25 } }, 2)
	bay(a, "💧", 2, "roi", 0.7, 22)
end)
them({ "mây mưa trên đầu", "buồn như mưa" }, "Buồn", "", "đám mây đen mưa ngay trên đầu", function(a)
	mat(a, "buon")
	dang(a, D.cuiBuon, 0.4)
	mayMua(a, 2.2)
end)
them({ "gục mặt", "gục xuống" }, "Buồn", "", "gục mặt xuống, hai tay buông thõng", function(a)
	mat(a, "buon")
	dang(a, { lung = { -40 }, dau = { -30 }, vt = { 20 }, vp = { 20 } }, 0.5)
	cho(1)
end, true)
them({ "nằm ăn vạ", "lăn ra ăn vạ" }, "Buồn", "", "nằm lăn ra đất giãy đành đạch ăn vạ", function(a)
	mat(a, "khoc")
	nam(a, true, 0.35)
	chu(a, "OA OA!", XANH)
	for i = 1, 6 do
		dang(a, if i % 2 == 0 then { ht = { 50 }, gp = { -40 }, vt = { 0, 0, -120 } } else { hp = { 50 }, gt = { -40 }, vp = { 0, 0, 120 } }, 0.15)
		cho(0.15)
	end
	bay(a, "💧", 4, "phun", 0.8, 22)
end, true)

-- ===== TỨC GIẬN =====
them({ "giậm chân", "dậm chân" }, "Tức giận", "", "giậm chân bình bịch", function(a)
	mat(a, "tucgian")
	chu(a, "HỨ!", DO)
	for i = 1, 4 do
		dang(a, if i % 2 == 0 then { ht = { 50 }, gt = { -60 }, vt = { 0, 0, -25 }, vp = { 0, 0, 25 }, kt = { 60 }, kp = { 60 } }
			else { hp = { 50 }, gp = { -60 }, vt = { 0, 0, -25 }, vp = { 0, 0, 25 }, kt = { 60 }, kp = { 60 } }, 0.1)
		cho(0.12)
		dang(a, D.tayChongHong, 0.06)
		pcall(C.rung, 0.12, 0.4)
		cho(0.1)
	end
end)
them({ "bốc khói", "tức bốc khói", "nổi khùng" }, "Tức giận", "", "đầu bốc khói, người run lên vì giận", function(a)
	mat(a, "tucgian")
	dang(a, D.nanhVai, 0.2)
	task.spawn(function()
		for _ = 1, 4 do
			pcall(C.khoi, a.head.Position + Vector3.new(0, 1.6, 0))
			task.wait(0.35)
		end
	end)
	bay(a, "💢", 3, "len", 1, 36)
	rung(a, 0.1, 1.4)
end)
them({ "quát", "quát lớn", "hét lên" }, "Tức giận", "", "chồm người tới quát lớn", function(a)
	mat(a, "tucgian")
	dang(a, { lung = { -15 }, dau = { 10 }, vt = { 0, 0, -40 }, vp = { 0, 0, 40 }, kt = { 60 }, kp = { 60 } }, 0.15)
	pcall(C.rung, 0.4, 1)
	chu(a, "!!!", DO, 260)
	cho(0.8)
end)
them({ "đấm tay vào lòng bàn tay", "bẻ tay" }, "Tức giận", "", "đấm tay vào lòng bàn tay đe doạ", function(a)
	mat(a, "nhamhiem")
	for _ = 1, 3 do
		dang(a, { vt = { 75, 0, 20 }, vp = { 95, 0, -10 }, kt = { 70 }, kp = { 50 } }, 0.12)
		cho(0.12)
		dang(a, D.dauTay, 0.07)
		cho(0.18)
	end
	chu(a, "BỐP!", DO)
end)
them({ "vung tay", "vung tay múa chân" }, "Tức giận", "", "vung tay loạn xạ", function(a)
	mat(a, "tucgian")
	chuoi(a, { { D.vungTay1, 0.15 }, { D.vungTay2, 0.15 } }, 3)
end)
them({ "hầm hầm", "giận dỗi" }, "Tức giận", "", "khoanh tay quay mặt đi, mặt hầm hầm", function(a)
	mat(a, "tucgian")
	dang(a, { vt = { 70, 0, 30 }, vp = { 70, 0, -30 }, kt = { 90 }, kp = { 90 }, dau = { 10, 40, 0 } }, 0.3)
	local g = goc(a)
	datGoc(a, g * CFrame.Angles(0, math.rad(150), 0), 0.4)
	cho(0.4)
	bay(a, "💢", 1, "dung", 1.2, 40)
	cho(1)
end, true)
them({ "chỉ mặt" }, "Tức giận", "Tên", "chỉ thẳng vào mặt người đó", function(a, dt)
	mat(a, "tucgian")
	if dt.nguoi then
		quayVe(a, dt.nguoi.root.Position)
	end
	dang(a, { vp = { 90, 0, 0 }, lung = { -12 } }, 0.15)
	chu(a, "NÀY!", DO)
	cho(0.9)
end)
them({ "đẩy" }, "Tức giận", "Tên", "đẩy người đó lùi lại", function(a, dt)
	local b = dt.nguoi
	if not b then
		return
	end
	toiGan(a, b, 3.6)
	mat(a, "tucgian")
	dang(a, D.dayToi, 0.12)
	local pb = b.root.CFrame
	local huong = phang(b.root.Position - a.root.Position).Unit
	local dich = M.timDuong(b, pb.Position, pb.Position + huong * 3.5)
	local cuoi = Vector3.new(dich[#dich].X, pb.Position.Y, dich[#dich].Z)
	if b.trangThai == "nam" or b._haThap then
		-- người kia đã ngã / đang ngồi (vd "+ Max > vấp ngã" chạy cùng lúc): cú ngã chính là kết quả cú đẩy,
		-- không dời thêm (dời sẽ cắt ngang động tác ngã, dựng đứng người đang nằm, lún chân xuống đất)
	else
		tw(b.root, { CFrame = CFrame.lookAt(cuoi, cuoi - huong) }, 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end
	mat(b, "ngacnhien")
	chu(b, "Á!", DO)
	cho(0.5)
	-- thu tay về, không giữ tư thế duỗi tay chạm vào người vừa bị đẩy
	dang(a, nil, 0.25)
end)

-- ===== SỢ HÃI =====
them({ "run cầm cập", "run lẩy bẩy" }, "Sợ hãi", "", "run cầm cập, mồ hôi túa ra", function(a)
	mat(a, "sohai")
	dang(a, D.soNguoi, 0.2)
	task.spawn(bay, a, "💦", 4, "phun", 0.9, 26)
	rung(a, 0.18, 1.6)
end)
them({ "trốn sau" }, "Sợ hãi", "Tên", "nấp sau lưng người đó", function(a, dt)
	local b = dt.nguoi
	if not b then
		return
	end
	local cam = workspace.CurrentCamera.CFrame.Position
	local sau = b.root.Position + phang(b.root.Position - cam).Unit * 2.6
	local duong = M.timDuong(a, a.root.Position, Vector3.new(sau.X, a.root.Position.Y, sau.Z))
	pcall(C.nen, a, "run")
	local truoc = a.root.Position
	for _, q in duong do
		local d = phang(q - truoc)
		if d.Magnitude > 0.05 then
			tw(a.root, { CFrame = CFrame.lookAt(q, q + d) }, d.Magnitude / 16)
			cho(d.Magnitude / 16)
		end
		truoc = q
	end
	pcall(C.nen, a, "idle")
	quayVe(a, cam)
	mat(a, "sohai")
	dang(a, D.soNguoi, 0.2)
	rung(a, 0.08, 0.8)
end, true)
them({ "nấp", "ngồi nấp", "cúi người nấp" }, "Sợ hãi", "", "ngồi thụp xuống, tay che đầu", function(a)
	mat(a, "sohai")
	dang(a, D.nap, 0.25)
	haThap(a, a.caoGoc * 0.4, 0.3)
	cho(0.5)
end, true)
them({ "bỏ chạy", "chạy trốn" }, "Sợ hãi", "Tên", "hoảng hốt bỏ chạy ra xa (khỏi người đó nếu có)", function(a, dt)
	mat(a, "sohai")
	chu(a, "Á Á!", DO)
	local tu = a.root.Position
	local tranh = if dt.nguoi then dt.nguoi.root.Position else tu - a.root.CFrame.LookVector * 4
	local huong = phang(tu - tranh)
	huong = if huong.Magnitude > 0.1 then huong.Unit else Vector3.new(1, 0, 0)
	local duong = M.timDuong(a, tu, tu + huong * 14)
	pcall(C.nen, a, "run", 1.3)
	local truoc = tu
	for _, q in duong do
		local d = phang(q - truoc)
		if d.Magnitude > 0.05 then
			tw(a.root, { CFrame = CFrame.lookAt(q, q + d) }, d.Magnitude / 20)
			cho(d.Magnitude / 20)
		end
		truoc = q
	end
	pcall(C.nen, a, "idle")
end)
them({ "ôm đầu", "ôm đầu sợ hãi" }, "Sợ hãi", "", "hai tay ôm đầu co rúm", function(a)
	mat(a, "sohai")
	dang(a, D.omDau, 0.2)
	rung(a, 0.1, 1)
end)
them({ "nhảy dựng", "giật bắn mình" }, "Sợ hãi", "", "giật mình nhảy dựng lên", function(a)
	mat(a, "sohai")
	dang(a, D.tayV, 0.06)
	chu(a, "Á!", DO, 240)
	bat(a, 2.4, 0.4)
	dang(a, D.soNguoi, 0.15)
	cho(0.3)
end)
them({ "lùi lại từ từ", "lùi từ từ" }, "Sợ hãi", "", "rón rén lùi từng bước", function(a)
	mat(a, "sohai")
	dang(a, D.soNguoi, 0.2)
	pcall(C.nen, a, "walk", 0.6)
	buoc(a, -4, 1.4)
	pcall(C.nen, a, "idle")
end)
them({ "toát mồ hôi", "đổ mồ hôi" }, "Sợ hãi", "", "mồ hôi túa ra như tắm", function(a)
	mat(a, "sohai")
	bay(a, "💦", 6, "phun", 1, 26)
	cho(0.6)
end)
them({ "ngất xỉu", "ngất" }, "Sợ hãi", "", "lảo đảo rồi ngã ngửa ra ngất", function(a)
	mat(a, "sohai")
	bay(a, "😵", 1, "dung", 1, 44)
	lacLu(a, 10, 0.3, 2)
	dang(a, D.hetHon, 0.2)
	nam(a, true, 0.5)
	bay(a, "⭐", 3, "vong", 1.5, 26)
	cho(0.6)
end, true)

-- ===== NGẠC NHIÊN =====
them({ "há hốc mồm", "há hốc" }, "Ngạc nhiên", "", "ngả người ra sau, há hốc mồm", function(a)
	mat(a, "ngacnhien")
	dang(a, D.ngaNguoc, 0.15)
	bay(a, "❗", 1, "dung", 1.1, 46, DO)
	cho(1)
end)
them({ "giật mình" }, "Ngạc nhiên", "", "giật mình, chấm than trên đầu", function(a)
	mat(a, "ngacnhien")
	bay(a, "❗", 1, "dung", 0.9, 46, DO)
	dang(a, D.tayV, 0.06)
	bat(a, 1.2, 0.3)
	dang(a, nil, 0.25)
	cho(0.3)
end)
them({ "dụi mắt" }, "Ngạc nhiên", "", "dụi mắt không tin nổi", function(a)
	mat(a, "ngacnhien")
	chuoi(a, { { D.duiMat1, 0.18 }, { D.duiMat2, 0.18 } }, 3)
	dang(a, nil, 0.2)
	bay(a, "❓", 1, "dung", 1, 44)
	cho(0.5)
end)
them({ "ngó nghiêng", "nhìn quanh" }, "Ngạc nhiên", "", "quay đầu nhìn trái nhìn phải", function(a)
	chuoi(a, { { D.nhinQuanh1, 0.35 }, { D.nhinQuanh2, 0.45 } }, 2)
	dang(a, nil, 0.25)
	bay(a, "❓", 1, "dung", 0.9, 40)
	cho(0.3)
end)
them({ "nhìn trời", "ngước nhìn" }, "Ngạc nhiên", "", "ngước mặt nhìn lên trời", function(a)
	mat(a, "ngacnhien")
	dang(a, { dau = { 40 }, lung = { 10 } }, 0.35)
	cho(1)
end)
them({ "ngã ngửa", "ngã ngửa vì sốc" }, "Ngạc nhiên", "", "sốc quá ngã ngửa ra sau", function(a)
	mat(a, "ngacnhien")
	chu(a, "HẢ?!", VANG)
	dang(a, D.ngaNguoc, 0.1)
	nam(a, true, 0.4)
	pcall(C.rung, 0.3, 0.6)
	cho(0.4)
end, true)
them({ "mắt chữ a mồm chữ o", "tròn mắt" }, "Ngạc nhiên", "", "tròn mắt kinh ngạc, dấu chấm hỏi chấm than", function(a)
	mat(a, "ngacnhien")
	bay(a, "⁉", 1, "dung", 1.2, 50, VANG)
	dang(a, D.tayV, 0.12)
	cho(0.9)
end)

-- ===== SUY NGHĨ =====
them({ "suy nghĩ", "nghĩ ngợi" }, "Suy nghĩ", "", "tay chống cằm, dấu hỏi trên đầu", function(a)
	dang(a, D.chongCam, 0.3)
	bay(a, "❓", 2, "len", 1.4, 40)
	cho(1.2)
end)
them({ "có ý tưởng", "nảy ra ý tưởng", "à ra thế" }, "Suy nghĩ", "", "giơ ngón tay lên, bóng đèn sáng trên đầu", function(a)
	mat(a, "vui")
	dang(a, { vp = { 160, 0, 0 }, kp = { 20 } }, 0.12)
	bay(a, "💡", 1, "dung", 1.3, 54)
	hieuUngAnh(a, VANG, 1.2)
	chu(a, "À!", VANG)
	cho(0.9)
end)
them({ "gãi cằm", "xoa cằm" }, "Suy nghĩ", "", "gãi cằm nghĩ ngợi", function(a)
	chuoi(a, { { D.gaiCam, 0.2 }, { D.chongCam, 0.2 } }, 3)
end)
them({ "đi đi lại lại", "đi qua đi lại" }, "Suy nghĩ", "", "đi tới đi lui suy tính", function(a)
	dang(a, { vt = { -20 }, vp = { -20 }, kt = { 30 }, kp = { 30 } }, 0.2)
	pcall(C.nen, a, "walk")
	for _ = 1, 2 do
		buoc(a, 4, 0.8)
		xoay(a, 180, 0.3)
	end
	pcall(C.nen, a, "idle")
end)
them({ "lẩm bẩm", "lầm bầm" }, "Suy nghĩ", "", "lẩm bẩm một mình", function(a)
	dang(a, D.chongCam, 0.2)
	for _ = 1, 3 do
		bay(a, "...", 1, "len", 0.8, 36)
		cho(0.35)
	end
end)
them({ "nheo mắt", "nghi ngờ" }, "Suy nghĩ", "", "nheo mắt nghi ngờ, nghiêng đầu", function(a)
	mat(a, "nhamhiem")
	dang(a, { dau = { 0, 0, 18 }, vt = { 70, 0, 30 }, vp = { 70, 0, -30 }, kt = { 90 }, kp = { 90 } }, 0.3)
	bay(a, "🤔", 1, "dung", 1.2, 44)
	cho(1)
end)

-- ===== GIAO TIẾP =====
them({ "cúi chào" }, "Giao tiếp", "", "cúi người chào lễ phép", function(a)
	mat(a, "vui")
	dang(a, D.chao, 0.35)
	cho(0.6)
	dang(a, nil, 0.3)
	cho(0.3)
end)
them({ "chào kiểu quân đội", "chào nghiêm", "giơ tay chào" }, "Giao tiếp", "", "đứng nghiêm giơ tay chào", function(a)
	dang(a, D.chaoQuanDoi, 0.2)
	cho(1)
end)
them({ "gật đầu" }, "Giao tiếp", "", "gật gật đầu đồng ý", function(a)
	chuoi(a, { { { dau = { -22 } }, 0.15 }, { {}, 0.15 } }, 3)
end)
them({ "lắc đầu" }, "Giao tiếp", "", "lắc đầu không đồng ý", function(a)
	chuoi(a, { { D.nhinQuanh1, 0.15 }, { D.nhinQuanh2, 0.2 } }, 3)
	dang(a, nil, 0.15)
	cho(0.15)
end)
them({ "vẫy gọi", "ngoắc tay" }, "Giao tiếp", "", "ngoắc tay gọi lại gần", function(a)
	chuoi(a, { { D.vayGoi, 0.18 }, { D.vayGoi2, 0.18 } }, 3)
end)
them({ "vẫy tay tạm biệt", "tạm biệt" }, "Giao tiếp", "", "vẫy cả hai tay tạm biệt", function(a)
	mat(a, "vui")
	chuoi(a, { { { vt = { 0, 0, -150 }, vp = { 0, 0, 150 } }, 0.2 }, { { vt = { 0, 0, -120 }, vp = { 0, 0, 120 } }, 0.2 } }, 3)
	chu(a, "BYE BYE!", XANH)
end)
them({ "thì thầm với", "thì thầm" }, "Giao tiếp", "Tên", "ghé tai người đó thì thầm", function(a, dt)
	toiGan(a, dt.nguoi, 2.4)
	dang(a, D.thiTham, 0.25)
	for _ = 1, 3 do
		bay(a, "💬", 1, "len", 0.8, 30)
		cho(0.35)
	end
end)
them({ "bắt tay" }, "Giao tiếp", "Tên", "bắt tay người đó", function(a, dt)
	local b = dt.nguoi
	toiGan(a, b, 2.8)
	if b then
		quayVe(b, a.root.Position)
		dang(b, D.batTay, 0.2)
	end
	dang(a, D.batTay, 0.2)
	cho(0.25)
	for _ = 1, 3 do
		dang(a, { vp = { 70, 0, -5 }, kp = { 15 } }, 0.1)
		if b then
			dang(b, { vp = { 70, 0, -5 }, kp = { 15 } }, 0.1)
		end
		cho(0.12)
		dang(a, D.batTay, 0.1)
		if b then
			dang(b, D.batTay, 0.1)
		end
		cho(0.12)
	end
	if b then
		dang(b, nil, 0.2)
	end
end)
them({ "vỗ vai" }, "Giao tiếp", "Tên", "vỗ vai người đó", function(a, dt)
	toiGan(a, dt.nguoi, 2.6)
	for _ = 1, 2 do
		dang(a, D.voVai, 0.12)
		cho(0.15)
		dang(a, { vp = { 80, 0, -15 }, kp = { 15 } }, 0.1)
		cho(0.12)
	end
	chu(a, "BỘP BỘP", VANG, 160)
end)
them({ "đập tay", "đập tay với" }, "Giao tiếp", "Tên", "hai người đập tay chúc mừng", function(a, dt)
	local b = dt.nguoi
	toiGan(a, b, 2.8)
	mat(a, "cuoi")
	if b then
		quayVe(b, a.root.Position)
		mat(b, "cuoi")
		task.spawn(function()
			dang(b, D.dapTay, 0.15)
			bat(b, 1.2, 0.35)
		end)
	end
	dang(a, D.dapTay, 0.15)
	bat(a, 1.2, 0.35)
	chu(a, "BỐP!", VANG)
	bay(a, "✨", 4, "phun", 0.8, 28)
	cho(0.3)
	if b then
		dang(b, nil, 0.25)
	end
end)
them({ "ôm", "ôm chầm" }, "Giao tiếp", "Tên", "chạy tới ôm chầm lấy người đó", function(a, dt)
	local b = dt.nguoi
	toiGan(a, b, 2)
	mat(a, "vui")
	if b then
		quayVe(b, a.root.Position)
		mat(b, "vui")
		dang(b, D.omNguoi, 0.25)
	end
	dang(a, D.omNguoi, 0.25)
	bay(a, "💖", 3, "len", 1.3, 34)
	cho(1.2)
	if b then
		dang(b, nil, 0.3)
	end
end)
them({ "kéo tay" }, "Giao tiếp", "Tên", "nắm tay kéo người đó đi theo", function(a, dt)
	local b = dt.nguoi
	toiGan(a, b, 2.6)
	dang(a, { vp = { 60, 0, -10 } }, 0.15)
	if b then
		dang(b, { vt = { 60, 0, 10 } }, 0.15)
		local g = a.root.CFrame
		local huong = -g.LookVector
		local da = M.timDuong(a, a.root.Position, a.root.Position + phang(huong) * 6)
		local dichA = da[#da]
		pcall(C.nen, a, "walk")
		pcall(C.nen, b, "walk")
		tw(a.root, { CFrame = CFrame.lookAt(dichA, dichA + phang(huong)) }, 1)
		local pb = b.root.Position + phang(huong) * 5
		tw(b.root, { CFrame = CFrame.lookAt(pb, pb + phang(huong)) }, 1)
		cho(1)
		pcall(C.nen, a, "idle")
		pcall(C.nen, b, "idle")
		dang(b, nil, 0.2)
	end
end)
them({ "xin lỗi", "cúi đầu xin lỗi" }, "Giao tiếp", "", "cúi gập người xin lỗi", function(a)
	mat(a, "buon")
	dang(a, D.chaoSau, 0.35)
	chu(a, "XIN LỖI!", XANH)
	cho(1)
	dang(a, nil, 0.3)
	cho(0.3)
end)
them({ "cảm ơn", "chắp tay cảm ơn" }, "Giao tiếp", "", "chắp tay cúi đầu cảm ơn", function(a)
	mat(a, "vui")
	dang(a, D.chapTay, 0.25)
	cho(0.3)
	dang(a, { vt = { 60, 0, 30 }, vp = { 60, 0, -30 }, kt = { 70 }, kp = { 70 }, lung = { -30 }, dau = { -10 } }, 0.3)
	chu(a, "CẢM ƠN!", VANG)
	cho(0.8)
end)
them({ "gọi to", "gọi lớn" }, "Giao tiếp", "", "khum tay trước miệng gọi to", function(a)
	dang(a, D.tayLoa, 0.2)
	for _ = 1, 2 do
		chu(a, "Ê Ê!", VANG)
		cho(0.45)
	end
end)
them({ "nháy mắt" }, "Giao tiếp", "", "nháy mắt tinh nghịch", function(a)
	mat(a, "nhamhiem")
	dang(a, { dau = { 0, 0, 15 }, vp = { 80, 0, 0 }, kp = { 70 } }, 0.15)
	bay(a, "✨", 2, "dung", 0.9, 30)
	cho(0.8)
end)
them({ "chỉ đường", "chỉ về phía" }, "Giao tiếp", "nơi", "chỉ tay về một nơi", function(a, dt)
	if dt.diem then
		quayVe(a, dt.diem)
	end
	dang(a, D.chiTruoc, 0.2)
	cho(1)
end)
them({ "giơ tay phát biểu", "giơ tay xin phát biểu" }, "Giao tiếp", "", "giơ cao một tay xin phát biểu", function(a)
	dang(a, { vp = { 175, 0, 5 }, kp = { 5 } }, 0.2)
	bay(a, "✋", 1, "dung", 1, 40)
	cho(0.8)
end, true)
them({ "chắp tay", "chắp tay cầu xin" }, "Giao tiếp", "", "chắp hai tay trước ngực năn nỉ", function(a)
	mat(a, "buon")
	dang(a, D.chapTay, 0.25)
	for _ = 1, 3 do
		dang(a, { vt = { 75, 0, 30 }, vp = { 75, 0, -30 }, kt = { 70 }, kp = { 70 } }, 0.12)
		cho(0.12)
		dang(a, D.chapTay, 0.12)
		cho(0.12)
	end
	chu(a, "NĂN NỈ MÀ...", HONG, 200)
end, true)
them({ "khoác vai" }, "Giao tiếp", "Tên", "đứng cạnh khoác vai người đó", function(a, dt)
	local b = dt.nguoi
	if not b then
		return
	end
	local ben = b.root.CFrame * CFrame.new(-2.3, 0, 0)
	local duong = M.timDuong(a, a.root.Position, ben.Position)
	local q = duong[#duong]
	pcall(C.nen, a, "walk")
	tw(a.root, { CFrame = CFrame.lookAt(q, q + b.root.CFrame.LookVector) }, (q - a.root.Position).Magnitude / 9)
	cho((q - a.root.Position).Magnitude / 9)
	pcall(C.nen, a, "idle")
	dang(a, { vp = { 30, 0, 100 }, kp = { 40 } }, 0.25)
	mat(a, "vui")
	cho(0.8)
end, true)

-- ===== HÀI HƯỚC =====
them({ "vấp ngã", "vấp chân" }, "Hài hước", "", "vấp chân ngã sấp mặt", function(a)
	mat(a, "ngacnhien")
	dang(a, { lung = { -30 }, vt = { 120 }, vp = { 120 } }, 0.12)
	chu(a, "OÁI!", VANG)
	nam(a, false, 0.35)
	pcall(C.rung, 0.3, 0.7)
	cho(0.4)
end, true)
them({ "trượt chân", "trượt vỏ chuối" }, "Hài hước", "", "trượt chân ngã ngửa", function(a)
	mat(a, "sohai")
	dang(a, { hp = { 90 }, vt = { 0, 0, -120 }, vp = { 0, 0, 120 } }, 0.1)
	bat(a, 1.5, 0.3)
	nam(a, true, 0.25)
	chu(a, "BỊCH!", VANG)
	bay(a, "⭐", 3, "vong", 1.4, 26)
	cho(0.6)
end, true)
them({ "ôm bụng cười", "cười lăn lộn" }, "Hài hước", "", "ôm bụng cười ngặt nghẽo", function(a)
	mat(a, "cuoi")
	dang(a, D.omBung, 0.2)
	task.spawn(function()
		for i = 1, 4 do
			chu(a, "HA HA", DO)
			task.wait(0.35)
		end
	end)
	rung(a, 0.1, 1.5)
end)
them({ "lăn ra cười" }, "Hài hước", "", "nằm lăn ra đất cười", function(a)
	mat(a, "cuoi")
	nam(a, true, 0.35)
	dang(a, D.omBung, 0.2)
	task.spawn(function()
		for _ = 1, 4 do
			chu(a, "HA HA HA", DO)
			task.wait(0.4)
		end
	end)
	rung(a, 0.15, 1.5)
end, true)
them({ "chóng mặt", "hoa mắt" }, "Hài hước", "", "lảo đảo, sao bay quanh đầu", function(a)
	mat(a, "sohai")
	task.spawn(bay, a, "⭐", 3, "vong", 2, 26)
	dang(a, { dau = { 0, 0, 20 }, vt = { 0, 0, -40 }, vp = { 0, 0, 40 } }, 0.3)
	lacLu(a, 14, 0.5, 2)
end)
them({ "ngủ gật", "ngủ" }, "Hài hước", "", "gật gù ngủ, chữ Zzz bay lên", function(a)
	dang(a, { dau = { -35 }, vt = { 5 }, vp = { 5 } }, 0.6)
	for _ = 1, 3 do
		bay(a, "💤", 1, "len", 1.2, 36)
		cho(0.45)
	end
end, true)
them({ "ngáp", "ngáp dài" }, "Hài hước", "", "vươn tay ngáp dài", function(a)
	dang(a, D.vuonVai, 0.4)
	chu(a, "OÁP...", Color3.fromRGB(220, 220, 230))
	cho(1)
	dang(a, nil, 0.4)
	cho(0.3)
end)
them({ "vươn vai" }, "Hài hước", "", "vươn vai thật dài", function(a)
	dang(a, D.vuonVai, 0.5)
	cho(0.6)
	dang(a, D.daiTay, 0.3)
	cho(0.3)
end)
them({ "hắt xì" }, "Hài hước", "", "ngửa người rồi hắt xì thật to", function(a)
	dang(a, D.hatXiLui, 0.4)
	chu(a, "Á... Á...", Color3.fromRGB(220, 220, 230), 160)
	cho(0.6)
	dang(a, D.hatXiToi, 0.08)
	chu(a, "HẮT XÌ!", VANG, 260)
	pcall(C.rung, 0.25, 0.8)
	bay(a, "💦", 5, "phun", 0.7, 22)
	cho(0.5)
end)
them({ "đau bụng", "ôm bụng" }, "Hài hước", "", "ôm bụng nhăn nhó", function(a)
	mat(a, "khoc")
	dang(a, D.omBung, 0.25)
	bay(a, "💦", 2, "len", 0.9, 24)
	rung(a, 0.06, 1)
end)
them({ "lêu lêu", "trêu chọc", "làm mặt xấu" }, "Hài hước", "", "đưa tay lên đầu vẫy vẫy trêu chọc", function(a)
	mat(a, "nhamhiem")
	chu(a, "LÊU LÊU!", HONG)
	chuoi(a, { { D.luoiTreu, 0.15 }, { { vt = { 150, 0, -60 }, vp = { 150, 0, 60 }, kt = { 100 }, kp = { 100 } }, 0.15 } }, 3)
	lacLu(a, 8, 0.25, 2)
end)
them({ "ngồi phịch xuống" }, "Hài hước", "", "ngồi phịch xuống đất", function(a)
	dang(a, D.ngoi, 0.15)
	haThap(a, a.caoGoc * 0.55, 0.2)
	pcall(C.rung, 0.15, 0.4)
	chu(a, "PHỊCH!", VANG, 160)
	cho(0.3)
end, true)
them({ "đứng hình", "đơ người" }, "Hài hước", "", "đứng sững như tượng, có tiếng quạ kêu", function(a)
	mat(a, "ngacnhien")
	dang(a, D.tayV, 0.05)
	bay(a, "...", 1, "dung", 1.5, 40)
	cho(1.4)
end)
them({ "che miệng cười", "cười khúc khích" }, "Hài hước", "", "lấy tay che miệng cười khúc khích", function(a)
	mat(a, "cuoi")
	dang(a, D.cheMieng, 0.2)
	bay(a, "hihi", 2, "len", 1, 34, HONG)
	rung(a, 0.05, 0.8)
end)
them({ "rùng mình" }, "Hài hước", "", "rùng mình nổi da gà", function(a)
	mat(a, "sohai")
	dang(a, D.soNguoi, 0.1)
	rung(a, 0.2, 0.5)
	dang(a, nil, 0.2)
	cho(0.2)
end)

-- ===== THỂ THAO, VẬN ĐỘNG =====
them({ "chạy tại chỗ" }, "Thể thao", "", "chạy bước nhỏ tại chỗ", function(a)
	pcall(C.nen, a, "run")
	for _ = 1, 6 do
		bat(a, 0.4, 0.2)
	end
	pcall(C.nen, a, "idle")
end)
them({ "khởi động", "tập thể dục" }, "Thể thao", "", "dang tay xoay người khởi động", function(a)
	chuoi(a, { { D.khoiDong1, 0.3 }, { D.khoiDong2, 0.3 } }, 2)
	chuoi(a, { { D.tayLen, 0.3 }, { D.tayDang, 0.3 } }, 2)
end)
them({ "hít đất", "chống đẩy" }, "Thể thao", "", "nằm sấp hít đất", function(a)
	nam(a, false, 0.35)
	dang(a, { vt = { 90 }, vp = { 90 } }, 0.2)
	local g = a.root.CFrame
	for i = 1, 4 do
		tw(a.root, { CFrame = g + Vector3.new(0, 1, 0) }, 0.25)
		cho(0.25)
		tw(a.root, { CFrame = g }, 0.25)
		cho(0.25)
		if i % 2 == 0 then
			chu(a, tostring(i), VANG, 120)
		end
	end
end, true)
them({ "squat", "nhún lên xuống" }, "Thể thao", "", "ngồi xuống đứng lên liên tục", function(a)
	local g = goc(a)
	for _ = 1, 3 do
		dang(a, D.ngoiXom, 0.3)
		datGoc(a, g - Vector3.new(0, a.caoGoc * 0.35, 0), 0.3)
		cho(0.3)
		dang(a, D.tayTruoc, 0.3)
		datGoc(a, g, 0.3)
		cho(0.3)
	end
end)
them({ "tập võ", "múa võ" }, "Thể thao", "", "đấm liên hoàn và đá chân", function(a)
	mat(a, "tucgian")
	chuoi(a, { { D.dam1, 0.12 }, { D.dam2, 0.12 } }, 3)
	dang(a, D.daChan, 0.12)
	chu(a, "HÂY YA!", DO)
	cho(0.35)
end)
them({ "đá chân", "đá" }, "Thể thao", "", "tung một cú đá", function(a)
	dang(a, D.gapChan, 0.12)
	cho(0.12)
	dang(a, D.daChan, 0.1)
	chu(a, "HỰ!", DO, 160)
	cho(0.35)
end)
them({ "lộn nhào", "lộn vòng" }, "Thể thao", "", "lộn nhào một vòng trên không", function(a)
	mat(a, "cuoi")
	dang(a, D.omGoi, 0.1)
	lon(a, -360, 0.7, 4)
	dang(a, D.tayV, 0.1)
	chu(a, "TA DA!", VANG)
	cho(0.3)
end)
them({ "nhảy cao", "bật cao" }, "Thể thao", "", "bật nhảy thật cao", function(a)
	dang(a, D.gapChan, 0.1)
	dang(a, D.tayLen, 0.1)
	bat(a, 5, 0.8)
end)
them({ "trồng cây chuối" }, "Thể thao", "", "lộn ngược trồng cây chuối", function(a)
	local g = goc(a)
	dang(a, D.tayLen, 0.2)
	tw(a.root, { CFrame = (g + Vector3.new(0, 0.6, 0)) * CFrame.Angles(math.rad(180), 0, 0) }, 0.4)
	cho(1.4)
	tw(a.root, { CFrame = g }, 0.35)
	cho(0.35)
end)
them({ "chạy vòng quanh" }, "Thể thao", "", "chạy một vòng nhỏ tại chỗ", function(a)
	local tam = a.root.Position + a.root.CFrame.LookVector * 3
	pcall(C.nen, a, "run")
	local bd = os.clock()
	local p0 = a.root.Position
	local g0 = math.atan2(p0.Z - tam.Z, p0.X - tam.X)
	while os.clock() - bd < 1.4 do
		local g = g0 + (os.clock() - bd) / 1.4 * math.pi * 2
		local p = tam + Vector3.new(math.cos(g) * 3, 0, math.sin(g) * 3)
		local t = Vector3.new(-math.sin(g), 0, math.cos(g))
		a.root.CFrame = CFrame.lookAt(Vector3.new(p.X, p0.Y, p.Z), Vector3.new(p.X, p0.Y, p.Z) + t)
		RunService.Heartbeat:Wait()
	end
	pcall(C.nen, a, "idle")
end)
them({ "nhảy hip hop" }, "Thể thao", "", "nhảy hip hop nhún theo nhịp", function(a)
	mat(a, "cuoi")
	bay(a, "🎵", 3, "len", 1.4, 30)
	for _ = 1, 4 do
		dang(a, D.hiphop1, 0.15)
		task.spawn(bat, a, 0.5, 0.3)
		cho(0.2)
		dang(a, D.hiphop2, 0.15)
		cho(0.2)
	end
end)
them({ "múa ba lê", "múa balê" }, "Thể thao", "", "kiễng chân xoay tròn duyên dáng", function(a)
	mat(a, "vui")
	dang(a, D.balet, 0.3)
	xoay(a, 720, 1.4, 0.5)
end)
them({ "nhảy robot" }, "Thể thao", "", "nhảy kiểu robot cứng đờ", function(a)
	for _ = 1, 3 do
		dang(a, D.robot1, 0.06)
		cho(0.3)
		dang(a, D.robot2, 0.06)
		cho(0.3)
	end
end)
them({ "nhảy disco" }, "Thể thao", "", "chỉ tay lên trời xuống đất kiểu disco", function(a)
	mat(a, "cuoi")
	bay(a, "🕺", 1, "dung", 1.2, 44)
	chuoi(a, { { D.disco1, 0.2 }, { D.disco2, 0.2 } }, 3)
end)
them({ "múa may", "múa tay" }, "Thể thao", "", "múa tay uyển chuyển", function(a)
	chuoi(a, { { D.mua1, 0.3 }, { D.mua2, 0.3 } }, 3)
end)
them({ "đánh đàn", "chơi đàn" }, "Thể thao", "", "giả vờ chơi đàn guitar", function(a)
	mat(a, "cuoi")
	dang(a, D.choiDan, 0.2)
	for _ = 1, 4 do
		dang(a, { vt = { 60, 0, 40 }, vp = { 30, 0, -30 }, kt = { 90 }, kp = { 50 } }, 0.1)
		bay(a, "🎸", 1, "len", 0.9, 30)
		cho(0.12)
		dang(a, D.choiDan, 0.1)
		cho(0.12)
	end
end)

-- ===== TƯ THẾ GIỮ (tới hành động sau) =====
them({ "ngồi xuống", "ngồi" }, "Tư thế", "", "ngồi bệt xuống đất", function(a)
	dang(a, D.ngoi, 0.3)
	haThap(a, a.caoGoc * 0.55, 0.35)
end, true)
them({ "ngồi xếp bằng" }, "Tư thế", "", "ngồi xếp bằng", function(a)
	dang(a, D.ngoiXepBang, 0.3)
	haThap(a, a.caoGoc * 0.6, 0.35)
end, true)
them({ "ngồi xổm" }, "Tư thế", "", "ngồi xổm", function(a)
	dang(a, D.ngoiXom, 0.3)
	haThap(a, a.caoGoc * 0.42, 0.3)
end, true)
them({ "nằm xuống", "nằm ngửa" }, "Tư thế", "", "nằm ngửa ra đất", function(a)
	nam(a, true, 0.5)
	dang(a, { vt = { 0, 0, -30 }, vp = { 0, 0, 30 } }, 0.3)
end, true)
them({ "nằm sấp" }, "Tư thế", "", "nằm sấp xuống đất", function(a)
	nam(a, false, 0.5)
end, true)
them({ "đứng nghiêm" }, "Tư thế", "", "đứng nghiêm, tay sát người", function(a)
	pcall(C.nen, a, nil)
	dang(a, D.nghiemTrang, 0.2)
	cho(0.3)
end, true)
them({ "dang tay", "dang rộng tay" }, "Tư thế", "", "dang rộng hai tay", function(a)
	dang(a, D.daiTay, 0.3)
	cho(0.4)
end, true)
them({ "tay chống hông", "chống tay vào hông" }, "Tư thế", "", "hai tay chống hông", function(a)
	dang(a, D.tayChongHong, 0.25)
	cho(0.3)
end, true)
them({ "đứng một chân" }, "Tư thế", "", "co một chân, dang tay giữ thăng bằng", function(a)
	dang(a, D.loCo, 0.3)
	lacLu(a, 6, 0.5, 2)
end, true)
them({ "giữ mũ", "chỉnh mũ" }, "Tư thế", "", "đưa tay chỉnh mũ ra vẻ ngầu", function(a)
	mat(a, "nhamhiem")
	dang(a, D.giuMu, 0.25)
	bay(a, "😎", 1, "dung", 1.1, 42)
	cho(0.8)
end)

-- ===== HIỆU ỨNG ĐẶC BIỆT =====
them({ "tim bay", "thả tim", "mắt trái tim" }, "Hiệu ứng", "", "trái tim bay quanh người", function(a)
	mat(a, "tim")
	dang(a, { vt = { 80, 0, 30 }, vp = { 80, 0, -30 }, kt = { 110 }, kp = { 110 } }, 0.25)
	bay(a, "💖", 6, "len", 1.5, 36)
	cho(0.8)
end)
them({ "mắt lấp lánh", "long lanh" }, "Hiệu ứng", "", "mắt lấp lánh ngưỡng mộ", function(a)
	mat(a, "tim")
	dang(a, D.chapTay, 0.25)
	bay(a, "✨", 6, "phun", 1.2, 30)
	cho(0.8)
end)
them({ "hào quang", "phát sáng" }, "Hiệu ứng", "", "toả hào quang rực rỡ", function(a)
	mat(a, "vui")
	dang(a, D.tayV, 0.3)
	hieuUngAnh(a, VANG, 1.8)
	bay(a, "✨", 8, "phun", 1.5, 30)
	cho(1.2)
end)
them({ "biến mất" }, "Hiệu ứng", "", "biến mất trong làn khói", function(a)
	pcall(C.khoi, a.root.Position)
	chu(a, "BÙM!", VANG)
	anHien(a, false, 0.35)
	a._an = true
end, true)
them({ "hiện ra", "xuất hiện" }, "Hiệu ứng", "", "hiện ra từ làn khói", function(a)
	pcall(C.khoi, a.root.Position)
	anHien(a, true, 0.35)
	a._an = false
	chu(a, "TA DA!", VANG)
	dang(a, D.tayV, 0.2)
	cho(0.4)
end)
them({ "sét đánh", "bị sét đánh" }, "Hiệu ứng", "", "tia sét đánh trúng, người cháy đen tóc dựng", function(a)
	mat(a, "ngacnhien")
	bay(a, "⚡", 3, "roi", 0.4, 60, VANG)
	hieuUngAnh(a, Color3.fromRGB(200, 220, 255), 0.6)
	pcall(C.rung, 0.4, 1.2)
	dang(a, D.tayV, 0.05)
	rung(a, 0.2, 0.6)
	pcall(C.khoi, a.head.Position)
	chu(a, "XÈO!", VANG)
	cho(0.4)
end)
them({ "lửa giận", "bừng bừng lửa giận" }, "Hiệu ứng", "", "lửa cháy phừng phừng quanh người", function(a)
	mat(a, "tucgian")
	dang(a, D.nanhVai, 0.2)
	hieuUngAnh(a, Color3.fromRGB(255, 110, 40), 1.6)
	bay(a, "🔥", 6, "len", 1.2, 38)
	rung(a, 0.08, 1.2)
end)
them({ "nhạc nổi lên", "hát" }, "Hiệu ứng", "", "nốt nhạc bay ra, nhún nhảy hát", function(a)
	mat(a, "vui")
	dang(a, D.tayLoa, 0.2)
	bay(a, "🎵", 6, "len", 1.5, 32)
	lacLu(a, 8, 0.4, 2)
end)
them({ "ngôi sao", "tỏa sáng như ngôi sao" }, "Hiệu ứng", "", "tạo dáng ngôi sao, sao bay khắp nơi", function(a)
	mat(a, "cuoi")
	dang(a, { vt = { 0, 0, -130 }, vp = { 0, 0, 130 }, ht = { 0, 0, -25 }, hp = { 0, 0, 25 } }, 0.2)
	bat(a, 1.5, 0.4)
	bay(a, "⭐", 8, "phun", 1.3, 32)
	cho(0.6)
end)
them({ "bay lên", "lơ lửng" }, "Hiệu ứng", "", "bay lơ lửng lên không trung rồi đáp xuống", function(a)
	local g = goc(a)
	dang(a, D.tayDang, 0.3)
	bay(a, "✨", 5, "phun", 1.2, 28)
	tw(a.root, { CFrame = g + Vector3.new(0, 4, 0) }, 0.8)
	cho(1.4)
	tw(a.root, { CFrame = g }, 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	cho(0.6)
end)
them({ "đóng băng", "đông cứng" }, "Hiệu ứng", "", "đóng băng cứng đờ vì lạnh hoặc sốc", function(a)
	mat(a, "ngacnhien")
	dang(a, D.tayV, 0.05)
	bay(a, "❄", 6, "phun", 1, 30, XANH)
	hieuUngAnh(a, XANH, 1.4)
	cho(1.2)
end)

-- ===== XE (xe điện mini; đang ngồi trên xe thì "chạy tới / đi tới" cũng là lái xe) =====
local function laiCung(them2)
	local t = table.clone(D.lai)
	for k, v in them2 do
		t[k] = v
	end
	return t
end
local function canXe(a)
	if not a.trenXe then
		M.lenXe(a)
	end
end
them({ "lên xe", "ngồi lên xe", "leo lên xe", "ngồi vào xe" }, "Xe", "", "ngồi vào xe điện mini của mình (chưa có xe thì xe hiện ra bên cạnh)", function(a)
	M.lenXe(a)
end, true)
them({ "xuống xe", "bước xuống xe", "ra khỏi xe" }, "Xe", "", "bước ra khỏi xe, xe đỗ lại tại chỗ", function(a)
	M.xuongXe(a)
end)
them({ "lái xe tới", "lái xe đến", "lái xe về", "lái tới" }, "Xe", "nơi", "lái xe tới một nơi hoặc tới cạnh một người (tự tránh vật cản)", function(a, dt)
	if dt.ten then
		laiToi(a, dt.ten, 16)
	end
end, true)
them({ "phóng xe tới", "phóng nhanh tới", "tăng tốc tới", "đua xe tới" }, "Xe", "nơi", "rồ ga phóng thật nhanh tới một nơi", function(a, dt)
	canXe(a)
	mat(a, "cuoi")
	chu(a, "VÚT!", VANG, 240)
	khoiSauXe(a.xe, 4)
	task.spawn(nghiengXe, a.xe, 6, 0.15)
	task.delay(0.3, function()
		if a.xe then
			nghiengXe(a.xe, 0, 0.2)
		end
	end)
	if dt.ten then
		laiToi(a, dt.ten, 30)
	end
	chu(a, "VÙ VÙ!", VANG, 180)
end, true)
them({ "phanh gấp", "thắng gấp", "phanh kít" }, "Xe", "", "phanh gấp, mũi xe chúi xuống, khói bánh xe", function(a)
	canXe(a)
	mat(a, "ngacnhien")
	local g = goc(a)
	dang(a, laiCung({ lung = { -25 }, dau = { -10 } }), 0.08)
	task.spawn(nghiengXe, a.xe, -9, 0.1)
	tw(a.root, { CFrame = g * CFrame.new(0, 0, -1.2) }, 0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	chu(a, "KÉT!!!", DO, 250)
	khoiSauXe(a.xe, 5)
	pcall(C.rung, 0.25, 0.6)
	cho(0.25)
	nghiengXe(a.xe, 0, 0.25)
	dang(a, D.lai, 0.2)
	cho(0.3)
end, true)
them({ "bấm còi", "bóp còi" }, "Xe", "", "bấm còi bíp bíp, đèn xe nháy", function(a)
	canXe(a)
	dang(a, laiCung({ vp = { 75, 0, -28 }, kp = { 45 } }), 0.1)
	chu(a, "BÍP BÍP!", VANG, 220)
	nhayDen(a.xe, 2)
	chu(a, "BÍP!", VANG, 180)
	nhayDen(a.xe, 1)
end, true)
them({ "lạng lách", "chạy zigzag", "đánh võng" }, "Xe", "", "lái xe lạng lách qua lại (không đâm vào vật cản)", function(a)
	canXe(a)
	mat(a, "cuoi")
	for i = 1, 4 do
		local g = goc(a)
		local dich = g.Position + g.LookVector * 3.5 + g.RightVector * (if i % 2 == 0 then 2 else -2)
		local duong = M.timDuong(a, a.root.Position, dich)
		local q = duong[#duong]
		local d = phang(q - a.root.Position)
		if d.Magnitude < 0.5 then
			break
		end
		tw(a.root, { CFrame = CFrame.lookAt(q, q + d) }, 0.35)
		cho(0.35)
	end
	local g = goc(a)
	tw(a.root, { CFrame = g }, 0.15)
	chu(a, "YEEE!", VANG)
	cho(0.15)
end, true)
them({ "quay đầu xe", "drift quay đầu", "quay xe" }, "Xe", "", "đánh lái quay đầu xe 180 độ, bánh xe rít", function(a)
	canXe(a)
	khoiSauXe(a.xe, 5)
	chu(a, "KÍTTT!", DO, 230)
	xoay(a, 180, 0.6)
	cho(0.2)
end, true)
them({ "lùi xe", "de xe" }, "Xe", "", "lùi xe lại vài bước", function(a)
	canXe(a)
	dang(a, laiCung({ dau = { 0, 70, 0 }, lung = { 0, 20, 0 } }), 0.2)
	buoc(a, -5, 1.2)
	dang(a, D.lai, 0.2)
	cho(0.2)
end, true)
them({ "dừng xe", "đỗ xe", "tấp xe vào lề" }, "Xe", "", "từ từ dừng xe lại", function(a)
	canXe(a)
	task.spawn(nghiengXe, a.xe, -3, 0.2)
	cho(0.25)
	nghiengXe(a.xe, 0, 0.25)
end, true)
them({ "xe bốc khói", "xe hỏng", "xe chết máy" }, "Xe", "", "xe hỏng bốc khói nghi ngút, rung bần bật", function(a)
	canXe(a)
	mat(a, "ngacnhien")
	task.spawn(function()
		for _ = 1, 6 do
			if a.xe then
				pcall(C.khoi, (a.xe.cf * CFrame.new(0, 1.2, -1.8)).Position)
			end
			task.wait(0.3)
		end
	end)
	chu(a, "XÌ XÌ...", Color3.fromRGB(200, 200, 210))
	rung(a, 0.12, 1.2)
	mat(a, "buon")
	bay(a, "💦", 3, "phun", 0.9, 26)
	cho(0.4)
end, true)
them({ "vẫy tay từ trên xe", "vẫy tay trên xe" }, "Xe", "", "vừa ngồi lái vừa vẫy tay chào", function(a)
	canXe(a)
	mat(a, "vui")
	chuoi(a, { { laiCung({ vt = { 0, 0, -150 } }), 0.2 }, { laiCung({ vt = { 0, 0, -120 } }), 0.2 } }, 3)
	dang(a, D.lai, 0.2)
end, true)

-- ===== HỌC TỪ KÊNH GỐC (2026-12-12): động tác dứt khoát, giữ dáng, chữ hiệu ứng bung quanh người =====
local TRANG_CHU = Color3.new(1, 1, 1)
local function chuBung(a, tu: { string }, so: number, khoang: number)
	task.spawn(function()
		for i = 1, so do
			bay(a, tu[(i - 1) % #tu + 1], 1, "phun", 1.1, math.random(28, 44), TRANG_CHU)
			task.wait(khoang)
		end
	end)
end
them({ "cười ha hả", "cười lớn", "cười sặc sụa" }, "Hài hước", "", "ngửa người ra sau cười ha hả, chữ Ha Ha bung quanh người", function(a)
	mat(a, "cuoilan")
	chuBung(a, { "Ha", "HA", "ha", "Ha Ha", "HA!" }, 12, 0.14)
	for i = 1, 6 do
		local nga = if i % 2 == 0 then 8 else 22
		dang(a, { lung = { nga }, dau = { nga + 6 }, vt = { 25, 0, -35 }, vp = { 25, 0, 35 }, kt = { 60 }, kp = { 60 } }, 0.16)
		cho(0.2)
	end
end)
them({ "cười đểu", "cười khẩy", "cười nham hiểm" }, "Hài hước", "", "chống hông ưỡn người cười khẩy, vai rung rung", function(a)
	mat(a, "nhamhiem")
	chuBung(a, { "Hehe", "he", "Hehe..." }, 5, 0.3)
	for i = 1, 6 do
		dang(a, { vt = { 0, 0, -30 }, vp = { 0, 0, 30 }, kt = { 60 }, kp = { 60 }, lung = { 6 + (i % 2) * 6 }, dau = { 10 } }, 0.14)
		cho(0.18)
	end
end)
them({ "hốt hoảng", "giơ tay hoảng hốt", "hoảng loạn" }, "Sợ hãi", "", "giật nảy, hai tay vung lên trời, lùi lại, run bần bật", function(a)
	mat(a, "hoangloan")
	bay(a, "❗", 1, "dung", 0.9, 50, DO)
	dang(a, { vt = { 165, 0, -30 }, vp = { 165, 0, 30 }, kt = { 20 }, kp = { 20 }, lung = { 12 }, dau = { 12 } }, 0.08)
	task.spawn(bay, a, "💦", 5, "phun", 0.9, 26)
	buoc(a, -1.4, 0.25)
	chu(a, "ÁÁÁ!", DO, 260)
	rung(a, 0.12, 0.9)
end)
them({ "khoanh tay", "khoanh tay ngầu" }, "Tư thế", "", "khoanh tay trước ngực, ưỡn người ra vẻ ngầu", function(a)
	mat(a, "tuman")
	dang(a, { vt = { 70, 0, 30 }, vp = { 70, 0, -30 }, kt = { 95 }, kp = { 95 }, lung = { 4 }, dau = { 6 } }, 0.2)
	cho(0.5)
end, true)
them({ "tạo dáng ngầu", "pose ngầu" }, "Tư thế", "", "một tay chống hông, một tay vuốt tóc, lấp lánh", function(a)
	mat(a, "tuman")
	dang(a, { vt = { 0, 0, -30 }, kt = { 60 }, vp = { 160, 0, -25 }, kp = { 110 }, dau = { 0, -15, 8 }, lung = { 0, 12, 0 } }, 0.18)
	bay(a, "✨", 4, "phun", 1, 30)
	cho(0.8)
end, true)
them({ "nhún vai", "không biết" }, "Giao tiếp", "", "nhún vai, ngửa hai tay, nghiêng đầu", function(a)
	mat(a, "boiroi")
	dang(a, { vt = { 15, 0, -35 }, vp = { 15, 0, 35 }, kt = { 75 }, kp = { 75 }, dau = { 0, 0, 12 } }, 0.15)
	local g = goc(a)
	datGoc(a, g + Vector3.new(0, 0.25, 0), 0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	cho(0.12)
	datGoc(a, g, 0.15)
	bay(a, "❓", 1, "dung", 1, 44)
	cho(0.7)
end)
them({ "xua tay", "lắc tay từ chối" }, "Giao tiếp", "", "đưa hai tay ra trước xua lia lịa, lắc đầu", function(a)
	mat(a, "khinhbi")
	chu(a, "KHÔNG!", DO)
	for i = 1, 4 do
		local s = if i % 2 == 0 then 1 else -1
		dang(a, { vt = { 80, 0, 10 * s }, vp = { 80, 0, 10 * s }, kt = { 20 }, kp = { 20 }, dau = { 0, 18 * s, 0 } }, 0.1)
		cho(0.13)
	end
end)
them({ "giải thích", "thuyết phục" }, "Giao tiếp", "", "vừa nói vừa khoa tay, gật gù, chồm người về phía trước", function(a)
	mat(a, "binhthuong")
	local ds = {
		{ vp = { 55, 0, -15 }, kp = { 35 }, lung = { -6 }, dau = { 6 } },
		{ vt = { 45, 0, -25 }, vp = { 45, 0, 25 }, kt = { 30 }, kp = { 30 }, lung = { -4 }, dau = { -4, 0, 8 } },
		{ vp = { 80, 0, -5 }, kp = { 10 }, lung = { -8 }, dau = { 4 } },
		{ vt = { 55, 0, 15 }, kt = { 35 }, lung = { -5 }, dau = { 0, 0, -8 } },
	}
	for i = 1, 6 do
		dang(a, ds[(i - 1) % #ds + 1], 0.18)
		cho(0.42)
	end
end)
them({ "vẫy tay chào", "vẫy chào" }, "Giao tiếp", "", "giơ một tay vẫy chào thân thiện", function(a)
	mat(a, "vui")
	for i = 1, 5 do
		dang(a, { vp = { 165, 0, if i % 2 == 0 then -25 else 10 }, kp = { 25 }, dau = { 0, 0, -8 } }, 0.12)
		cho(0.15)
	end
end)
them({ "đập tay lên trán", "facepalm" }, "Hài hước", "", "lấy tay đập lên trán, cúi đầu ngán ngẩm", function(a)
	mat(a, "chan")
	dang(a, { vp = { 125, 0, -30 }, kp = { 115 }, dau = { -18 }, lung = { -6 } }, 0.1)
	pcall(C.rung, 0.15, 0.3)
	chu(a, "HAIZZ...", XANH)
	cho(1)
end)
them({ "đi rón rén", "rón rén" }, "Hài hước", "", "khom người, hai tay giơ trước ngực, bước rón rén từng bước", function(a)
	mat(a, "nghingo")
	dang(a, { lung = { -18 }, dau = { 12 }, vt = { 70, 0, -20 }, vp = { 70, 0, 20 }, kt = { 100 }, kp = { 100 } }, 0.2)
	for _ = 1, 4 do
		buoc(a, 0.9, 0.4)
		cho(0.15)
	end
end)
them({ "đấm", "đấm vào", "tung cú đấm" }, "Tức giận", "Tên", "lao tới lấy đà tung cú đấm, người kia văng ra", function(a, dt)
	local b = dt.nguoi
	if not b then
		return
	end
	toiGan(a, b, 2.4)
	mat(a, "tucgian")
	-- lấy đà: vặn người, kéo tay ra sau
	dang(a, { vp = { 50, 0, 45 }, kp = { 110 }, lung = { 0, 30, 0 }, vt = { 60, 0, -10 }, kt = { 90 } }, 0.14)
	cho(0.18)
	-- tung đấm
	dang(a, { vp = { 90, 0, 0 }, kp = { 0 }, lung = { -15, -25, 0 }, vt = { 40, 0, -10 }, kt = { 90 } }, 0.05)
	cho(0.05)
	pcall(C.rung, 0.5, 0.35)
	chu(b, "BỐP!", DO, 260)
	bay(b, "💥", 2, "phun", 0.6, 46)
	local pb = b.root.CFrame
	local huong = phang(b.root.Position - a.root.Position).Unit
	local dich = M.timDuong(b, pb.Position, pb.Position + huong * 4)
	mat(b, "choang")
	tw(b.root, { CFrame = CFrame.lookAt(dich[#dich], dich[#dich] - huong) * CFrame.Angles(math.rad(-15), 0, 0) }, 0.25,
		Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	cho(0.3)
	tw(b.root, { CFrame = CFrame.lookAt(dich[#dich], dich[#dich] - huong) }, 0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	cho(0.5)
end)

---------------------------------------------------------------- khớp tên hành động
local daChuan = false
local function chuanHoa()
	if daChuan then
		return
	end
	daChuan = true
	for _, x in DS do
		x.k = C.khongDau(x.ten)
	end
	table.sort(DS, function(x, y)
		return #x.k > #y.k
	end)
end

-- trả các khớp, thân người về bình thường (trước khi đi hoặc làm hành động khác)
function M.datLai(a)
	if a.trenXe then
		-- đang lái xe: giữ tư thế ngồi lái, độ cao ghế
		dang(a, D.lai, 0.15)
		local g = goc(a)
		if math.abs(a.root.Position.Y - g.Y) > 0.05 then
			tw(a.root, { CFrame = g }, 0.15)
			task.wait(0.15)
		end
		return
	end
	if a._coDang then
		dang(a, nil, 0.2)
	end
	if a._haThap then
		local g = goc(a)
		a._haThap = false
		if a.trangThai == "nam" then
			a.trangThai = "dung"
		end
		-- đứng lên từ tư thế nằm/ngồi: không để đầu, tay quét xuống dưới sàn trong lúc xoay
		M.chuyenSatDat(a, g, 0.25)
	end
end

-- bỏ chữ nối thừa trước tên người: "ôm lấy Tank", "bắt tay với Bella"
local function trimDu(s: string): string
	s = s:gsub("^%s+", ""):gsub("%s+$", "")
	for _, noi in { "voi ", "lay ", "cho ", "vao ", "khoi ", "cung " } do
		if s:sub(1, #noi) == noi then
			s = s:sub(#noi + 1)
		end
	end
	return s
end

local CAN_XUONG = {}
for _, t in { "ngồi khóc", "ôm gối", "quỳ gối", "nằm ăn vạ", "nấp", "ngất xỉu", "ngã ngửa", "đi đi lại lại", "vấp ngã",
	"trượt chân", "lăn ra cười", "ngồi phịch xuống", "lùi lại từ từ" } do
	CAN_XUONG[t] = true
end

function M.lam(a, k: string, goc0: string): boolean
	if not C then
		return false
	end
	chuanHoa()
	for _, x in DS do
		if k == x.k or k:sub(1, #x.k + 1) == x.k .. " " then
			local du = trimDu(k:sub(#x.k + 2))
			local dt = {}
			if du ~= "" then
				if x.can == "" then
					continue -- câu dài hơn tên hành động mà hành động không cần đối tượng: để DaoDien xử lý
				elseif x.can == "Tên" then
					local b = C.dienVien[du]
					if not b then
						continue -- không phải tên diễn viên (vd "ôm mặt"): để DaoDien xử lý
					end
					dt.nguoi = b
				else
					local diem, b = C.timDiem(a, du)
					if not diem then
						continue
					end
					dt.nguoi, dt.diem, dt.ten = b, diem, du
				end
			end
			-- hành động cần đứng dưới đất (nằm, ngồi, ôm người...): tự xuống xe trước
			if a.trenXe and x.nhom ~= "Xe"
				and (x.nhom == "Tư thế" or x.nhom == "Thể thao" or x.can == "Tên" or CAN_XUONG[x.goc1]) then
				M.xuongXe(a)
			end
			a._dangLam = true
			songTat(a)
			M.datLai(a)
			if a.base ~= "idle" and a.base ~= nil then
				pcall(C.nen, a, "idle")
			end
			local ok, e = pcall(x.f, a, dt)
			a._dangLam = false
			if not ok then
				warn("[PHIM] Lỗi hành động '" .. goc0 .. "': " .. tostring(e))
			end
			if a.trenXe then
				M.datLai(a)
			elseif not x.giu then
				dang(a, nil, 0.25)
				task.wait(0.2)
			end
			return true
		end
	end
	return false
end

function M.khoiTao(ctx)
	C = ctx
	batSong()
end

return M
