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
-- 2026-12-22: mốc "bục chiến thắng" trùng chỗ đặt vương miện -> tia dò đất chạm đỉnh vương miện, Mai bị đặt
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
	local lien = a.model:FindFirstChild("Vo_Than") -- thân 1 lưới có xương: hộp của lưới không gập theo, đo bằng các bộ phận gốc (đang ẩn)
	for _, p in a.model:GetDescendants() do
		if p:IsA("BasePart") and p ~= a.root and p ~= lien and (p.Transparency < 1 or (lien and p.Parent == a.model)) and not p:FindFirstAncestorWhichIsA("Accessory") then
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
	-- 2026-12-16: mỗi người một bề ngang thật (Bảo to, đầu chibi to): đi sát cột, góc quầy không bị xuyên vào thân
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
		local tron = p:IsA("Part") and p.Shape == Enum.PartType.Ball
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
		-- 2026-12-29: mặc bộ 3D thì khớp được gắn điểm mới (Vo_...RigAttachment). Đã nhớ điểm cũ từ trước lúc mặc thì hông, gối,
		-- lưng, cổ xoay vào điểm bỏ không -> ngồi, quỳ, cúi mà chân lưng vẫn thẳng, lún sàn. Điểm đổi thì dò lại.
		local cu = false
		for _, j in a._khop do
			if j.rb and j.rb.Attachment0 ~= j.diem then
				cu = true
				break
			end
		end
		if not cu then
			return a._khop
		end
		a._songViet = nil
	end
	local t = {}
	for _, j in a.model:GetDescendants() do
		if j:IsA("AnimationConstraint") and j.Attachment0 then
			local g = j.Attachment0.CFrame
			local _, do0 = g.Rotation:ToAxisAngle()
			-- Vai, khuỷu: LUÔN đi đường Transform. Thân không có góc nghỉ (có khớp) thì góc điểm gắn = 0 nhưng Roblox vẫn bù (đo: xoay 60 độ tay chỉ nhích 7-12).
			if math.abs(do0) > 0.08 or j.Name:find("Shoulder") or j.Name:find("Elbow") or j.Name:find("Wrist") then
				-- Vai, khuỷu của khớp kiểu mới: Roblox tự bù góc nghỉ của điểm gắn nên xoay Attachment KHÔNG nhúc nhích tay.
				-- Đặt dáng vào một biến ảo, vòng PreSimulation (batSong) nhân góc đó vào Transform của khớp.
				local v = Instance.new("CFrameValue")
				v.Value = g
				t[j.Name] = { o = v, p = "Value", goc = g, khop = j, bu = CFrame.identity, rb = j, diem = j.Attachment0 }
			else
				t[j.Name] = { o = j.Attachment0, p = "CFrame", goc = g, rb = j, diem = j.Attachment0 }
			end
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

-- KHOANH TAY, ÔM BỤNG THEO THÂN (2026-12-26, bản 2): coi cẳng tay, bàn tay là các ống tròn đúng độ dày của TỪNG nhân vật,
-- rồi dò góc vai, khuỷu, cổ tay sao cho tay này nằm TRÊN tay kia, áp vào ngực mà không ống nào đâm vào ống nào.
local function truc(y: Vector3, z: Vector3): CFrame -- hệ trục có Y đúng bằng y, Z gần z nhất
	local x = y:Cross(z).Unit
	return CFrame.fromMatrix(Vector3.zero, x, y, x:Cross(y))
end
-- độ dày ống từ hộp bao: hộp bao của ống dài L, bán kính r, hướng u: |u|*(L-2r) + 2r
local function banKinh(sz: Vector3, u: Vector3): number
	local ds = { { math.abs(u.X), sz.X }, { math.abs(u.Y), sz.Y }, { math.abs(u.Z), sz.Z } }
	local saa, sab, sbb, sat, sbt = 0, 0, 0, 0, 0
	for _, e in ds do
		saa += e[1] * e[1]; sab += e[1]; sbb += 1; sat += e[1] * e[2]; sbt += e[2]
	end
	local det = saa * sbb - sab * sab
	local r = if math.abs(det) > 1e-4 then (saa * sbt - sab * sat) / det / 2 else 0
	local nho = math.min(sz.X, sz.Y, sz.Z) / 2
	return math.clamp(r, nho * 0.6, nho)
end
local function cachDoan(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3): number -- khoảng cách hai đoạn thẳng
	local d1, d2, r = q1 - p1, q2 - p2, p1 - p2
	local a, e, f = d1:Dot(d1), d2:Dot(d2), d2:Dot(r)
	local c, b = d1:Dot(r), d1:Dot(d2)
	local den = a * e - b * b
	local s = if den > 1e-6 then math.clamp((b * f - c * e) / den, 0, 1) else 0
	local t = (b * s + f) / e
	if t < 0 then
		t = 0; s = math.clamp(-c / a, 0, 1)
	elseif t > 1 then
		t = 1; s = math.clamp((b - c) / a, 0, 1)
	end
	return ((p1 + d1 * s) - (p2 + d2 * t)).Magnitude
end
local function tinhTayThan(m: Model, kieu: string): { [string]: CFrame }?
	local than = m:FindFirstChild("UpperTorso") :: BasePart?
	if not than then
		return nil
	end
	local coVo = m:FindFirstChild("Vo_UpperTorso") ~= nil
	local co = (than :: BasePart).Size
	local khoanh = kieu == "khoanh"
	local khop: { [string]: any } = {}
	for _, j in m:GetDescendants() do
		if j:IsA("AnimationConstraint") then
			khop[j.Name] = j
		end
	end
	local tay = {}
	for i, ben in { "Left", "Right" } do
		local vai, khuyu, coTay = khop[ben .. "Shoulder"], khop[ben .. "Elbow"], khop[ben .. "Wrist"]
		local duoi, ban, tren = m:FindFirstChild(ben .. "LowerArm"), m:FindFirstChild(ben .. "Hand"), m:FindFirstChild(ben .. "UpperArm")
		if not (vai and khuyu and coTay and duoi and ban and tren) then
			return nil
		end
		local u1 = khuyu.Attachment0.Position - vai.Attachment1.Position
		local u2 = coTay.Attachment0.Position - khuyu.Attachment1.Position
		local a3 = coTay.Attachment1.Position
		local szBan, tamBan = (ban :: BasePart).Size, Vector3.zero
		local szDuoi = (duoi :: BasePart).Size
		local vb = m:FindFirstChild("Vo_" .. ben .. "Hand") :: BasePart?
		if vb and vb:FindFirstChildOfClass("Weld") then
			szBan, tamBan = vb.Size, (vb:FindFirstChildOfClass("Weld") :: Weld).C0.Position
		end
		local u3 = tamBan - a3
		local r3 = if vb then szBan.X * 0.3 else banKinh(szBan, u3.Unit) * 0.75
		-- vai đưa nhẹ ra trước, vào trong như người thật khi khoanh tay (tay ngắn, vai rộng mới với qua nhau được)
		local d = if i == 1 then 1 else -1
		local dua = if khoanh then Vector3.new(d * math.clamp(math.abs(vai.Attachment0.Position.X) - co.X * 0.375, u1.Magnitude * 0.1, u1.Magnitude * 0.45), 0, -u1.Magnitude * (if i == 1 then 0.15 elseif vb then 0.25 else 0.35)) else Vector3.zero
		tay[i] = {
			d = d, ben = ben, dua = dua, s = vai.Attachment0.Position + dua,
			u1 = u1.Unit, u2 = u2.Unit, u3 = u3.Unit, l1 = u1.Magnitude, l2 = u2.Magnitude,
			l3 = math.max(u3.Magnitude * (if vb then 1.7 else 2) - r3 * 0.5, 0.1),
			r1 = banKinh((tren :: BasePart).Size, u1.Unit), r2 = banKinh(szDuoi, u2.Unit) * (if vb then 1 else 0.8), r3 = r3,
		}
	end
	local day = co.Z / 2 * (if not coVo then 1 elseif khoanh then 0.95 else 1.15)
	local ngang = co.X / 2
	-- góc của mỗi tay: {vai ra trước, vai dang, cẳng quay ra trước, cẳng ngóc lên, bàn quay ra trước, bàn ngóc lên}
	local dau = if khoanh
		then { { 0.3, -0.2, 0.2, 0, -0.1, 0 }, { 0.45, -0.2, 0.35, 0.05, -0.1, 0 } }
		else { { 0.2, 0.3, 0.4, -0.1, 0, 0 }, { 0.2, 0.3, 0.4, -0.25, 0.1, -0.1 } }
	local function dung(t, g)
		local a, o, y2, p2, y3, p3 = g[1], g[2], g[3], g[4], g[5], g[6]
		local d1 = Vector3.new(-t.d * math.sin(o), -math.cos(a) * math.cos(o), -math.sin(a) * math.cos(o))
		local d2 = Vector3.new(t.d * math.cos(y2) * math.cos(p2), math.sin(p2), -math.sin(y2) * math.cos(p2))
		local d3 = Vector3.new(t.d * math.cos(y3) * math.cos(p3), math.sin(p3), -math.sin(y3) * math.cos(p3))
		local e = t.s + d1 * t.l1
		local w = e + d2 * t.l2
		return d1, d2, d3, e, w, w + d3 * t.l3
	end
	local function lun(p: Vector3, r: number): number -- lún vào thân (hộp bo tròn)
		if khoanh then -- cả hai tay phải nằm trước ngực, không vòng qua hông ra sau
			return -p.Z - day * (1 - math.clamp((math.abs(p.X) / ngang - 0.6) * 2, 0, 1)) - r
		end
		local qx = math.abs(p.X) - ngang * 0.8
		local qz = math.abs(p.Z) - day * 0.8
		local ngoai = Vector3.new(math.max(qx, 0), 0, math.max(qz, 0)).Magnitude + math.min(math.max(qx, qz), 0)
		return ngoai - day * 0.2 - r -- âm = lún
	end
	local function phat(g): number
		local L, R = tay[1], tay[2]
		local _, a2, a3, ae, aw, at = dung(L, g[1])
		local _, b2, b3, be, bw, bt = dung(R, g[2])
		local c = 0
		local function cham(p, q, r, p_, q_, r_, he)
			local h = cachDoan(p, q, p_, q_) - r - r_
			if h < 0.02 then
				c += (h - 0.02) ^ 2 * 400
			elseif he then
				c += h * h * he
			end
		end
		cham(ae, aw, L.r2, be, bw, R.r2)
		cham(ae, aw, L.r2, bw, bt, R.r3, 3) -- bàn tay phải tì lên cẳng tay trái
		cham(aw, at, L.r3, be, bw, R.r2, 3) -- bàn tay trái luồn dưới cẳng tay phải
		cham(aw, at, L.r3, bw, bt, R.r3)
		cham(L.s, ae, L.r1, bw, bt, R.r3)
		if khoanh then -- bàn tay trái giấu trong nách phải: tay áo phồng chỉ cần chạm mềm, kẻo bàn tay bị đẩy chổng lên
			local h = cachDoan(R.s, be, aw, at) - R.r1 - L.r3
			if h < 0 then
				c += h * h * 25
			end
		else
			cham(R.s, be, R.r1, aw, at, L.r3)
		end
		for i, x in { { L, a2, a3, ae, aw, at }, { R, b2, b3, be, bw, bt } } do
			local t, d2, d3, e, w, tip = x[1], x[2], x[3], x[4], x[5], x[6]
			for _, q in { { e:Lerp(w, 0.5), t.r2 }, { w, t.r2 }, { w:Lerp(tip, 0.5), t.r3 }, { tip, t.r3 } } do
				local h = lun(q[1], q[2]) + (if khoanh then q[2] * (if i == 1 then 1.1 else 0.2) else 0) -- tay trong áp sát ngực, khuất dưới tay ngoài
				c += if h < 0 then h * h * 150 else h * h * (if i == 1 then 1.5 else 0.4)
			end
			if khoanh then -- người dùng 2026-12-26: khuỷu gấp gần 90 độ, khuỷu nằm bên hông
				c += (e - t.s).Unit:Dot(d2) ^ 2 * 7 + math.max(0, t.d * e.X + ngang * 0.8) ^ 2 * 40
			end
			if khoanh then -- bắp tay buông xuống, không nhấc cao
				c += math.max(0, (e - t.s).Unit.Y + 0.6) ^ 2 * 25
			end
			local gap = math.acos(math.clamp(d2:Dot(d3), -1, 1))
			c += math.max(0, gap - 0.7) ^ 2 * 8 -- cổ tay không bẻ quá
			for k, v in g[i] do
				c += (v - dau[i][k]) ^ 2 * (if k == 1 then 2 elseif khoanh and k == 5 then 0.8 elseif khoanh and (k == 4 or k == 6) then 2.2 else 0.25)
			end
			local tamY = if khoanh then t.s.Y - t.l1 * 0.9 else t.s.Y - t.l1 * 1.15
			c += (w.Y - tamY) ^ 2 * 0.8
		end
		if khoanh then -- hai bàn tay với qua giữa ngực, tay phải nằm trên tay trái
			if coVo then -- mô hình có khớp bàn tay to: bàn tay trái giấu hẳn sau cẳng tay phải, không thò xuống dưới (người dùng 2026-12-26)
				local giua = be:Lerp(bw, 0.7).Y
				c += ((aw:Lerp(at, 0.5).Y - giua) ^ 2 + (at.Y - giua) ^ 2) * 25 + (bw:Lerp(bt, 0.5).Y - ae:Lerp(aw, 0.7).Y) ^ 2 * 6
			else
				c += (bw:Lerp(bt, 0.5).Y - aw:Lerp(at, 0.5).Y - R.r3 * 0.35) ^ 2 * 6
			end
			c += math.max(0, aw.Y - bw.Y + 0.02) ^ 2 * 30 -- cổ tay trái không cao hơn cổ tay phải
			for i, w in { aw, bw } do
				c += math.max(0, ngang * 0.25 - tay[i].d * w.X) ^ 2 * 9
			end
			c += math.max(0, bw:Lerp(bt, 0.5).Z - aw:Lerp(at, 0.5).Z + L.r3 + R.r3) ^ 2 * 20
		end
		return c
	end
	local g = { table.clone(dau[1]), table.clone(dau[2]) }
	local tot = phat(g)
	local buoc = 0.3
	while buoc > 0.008 do
		local doi = false
		for i = 1, 2 do
			for k = 1, 6 do
				for _, h in { buoc, -buoc } do
					local cu = g[i][k]
					g[i][k] = math.clamp(cu + h, -1.2, 1.35)
					local moi = phat(g)
					if moi < tot - 1e-6 then
						tot = moi
						doi = true
					else
						g[i][k] = cu
					end
				end
			end
		end
		if not doi then
			buoc *= 0.6
		end
	end
	local kq: { [string]: CFrame } = {}
	local tr = Vector3.new(0, 0, 1)
	for i, t in tay do
		local d1, d2, d3 = dung(t, g[i])
		local cong = (d2 - d1 * d2:Dot(d1)).Unit -- khuỷu gập về phía trước (-Z) của cánh tay
		local r1 = truc(-d1, -cong) * truc(-t.u1, tr):Inverse()
		local x = (-d1):Cross(-cong).Unit
		local r2 = truc(-d2, x:Cross(-d2)) * truc(-t.u2, tr):Inverse()
		local r3 = truc(-d3, x:Cross(-d3)) * truc(-t.u3, tr):Inverse()
		kq[t.ben .. "Shoulder"] = CFrame.new(t.dua) * r1
		kq[t.ben .. "Elbow"] = r1:Inverse() * r2
		kq[t.ben .. "Wrist"] = r2:Inverse() * r3
	end
	return kq
end

-- mô hình có khớp (người dùng 2026-12-26: cơ thể không được xuyên bộ phận nào vào nhau): dáng khoanh tay, ôm bụng đã dò sẵn trên đúng
-- lưới 3D của TỪNG bộ áo, đo cả ngực, hai cẳng tay, hai bàn tay. Mỗi khớp: dời x, y, z rồi trục quay * góc (radian).
local TAY_CO_KHOP: { [string]: { [string]: { [string]: { number } } } } = {}
local function tayDaDo(m: Model, kieu: string): { [string]: CFrame }?
	local bo = TAY_CO_KHOP[tostring(m:GetAttribute("PH_MaVo"))]
	local b = bo and bo[kieu]
	if not b then
		return nil
	end
	local kq = {}
	for ten, v in b do
		local q = Vector3.new(v[4], v[5], v[6])
		kq[ten] = CFrame.new(v[1], v[2], v[3]) * CFrame.fromAxisAngle(q.Unit, q.Magnitude)
	end
	return kq
end

-- CHỐNG XUYÊN TAY CHO mô hình có khớp (2026-12-27): MoHinh3D.lua ghi sẵn vào nhân vật (thuộc tính PH_SuaTay) góc tay đã dò trên lưới 3D thật
-- của đúng bộ áo đó. Khoá "dáng" = nguyên văn các góc của dáng; đổi góc một dáng trong file này thì khoá không khớp -> dùng góc gốc
-- (phải dò lại: thung_rac/do_xuyen_mau_20261227). Khoá "@tên" = phần bù nhân thêm vào hoạt hình Roblox (đi, chạy, vẫy tay...).
local THU_TU = { "dau", "lung", "vt", "vp", "kt", "kp", "tt", "tp", "ht", "hp", "gt", "gp", "ct", "cp" }
local TEN_SUA = { "LeftShoulder", "LeftElbow", "LeftWrist", "RightShoulder", "RightElbow", "RightWrist" }
local TAY_BU = { LeftShoulder = true, LeftElbow = true, LeftWrist = true, RightShoulder = true, RightElbow = true, RightWrist = true }
local function khoaDang(t: any): string
	if t.khoa then
		return t.khoa -- dáng đã sửa chân: tay vẫn tra bảng góc dò theo khoá cũ
	end
	local ds = {}
	for _, n in THU_TU do
		local g = t[n]
		if g then
			table.insert(ds, string.format("%s%g,%g,%g", n, (g[1] or 0) + 0, (g[2] or 0) + 0, (g[3] or 0) + 0))
		end
	end
	return table.concat(ds, "|")
end
local function suaTay(a, khoa: string): { [string]: { number } }?
	if a._suaTay == nil then
		local kq: any = false
		local s = a.model:GetAttribute("PH_SuaTay")
		if type(s) == "string" then
			kq = {}
			for dong in s:gmatch("[^\n]+") do
				local k, v = dong:match("^(.-)=(.+)$")
				if k then
					local so = v:split(",")
					local b = {}
					for i, ten in TEN_SUA do
						b[ten] = { tonumber(so[i * 3 - 2]) or 0, tonumber(so[i * 3 - 1]) or 0, tonumber(so[i * 3]) or 0 }
						-- 6 số cuối (nếu có): dời hai vai ra trước/vào trong (stud) để bàn tay với tới mặt, tới nhau
						local v = if ten == "LeftShoulder" then 18 elseif ten == "RightShoulder" then 21 else nil
						if v and so[v + 1] then
							b[ten].doi = Vector3.new(tonumber(so[v + 1]) or 0, tonumber(so[v + 2]) or 0, tonumber(so[v + 3]) or 0)
						end
						-- 4 số nữa (nếu có): giãn khuỷu, cổ tay trái rồi phải, dọc theo xương (ẩn trong ống tay áo), cho người bụng to tay ngắn
						local g = if ten == "LeftElbow" then 25 elseif ten == "LeftWrist" then 26 elseif ten == "RightElbow" then 27 elseif ten == "RightWrist" then 28 else nil
						if g and so[g] then
							b[ten].doi = Vector3.new(0, -(tonumber(so[g]) or 0), 0)
						end
					end
					-- "@tên#giây": phần bù riêng từng mốc của hoạt hình
					local goc, luc = k:match("^(@.-)#([%d%.]+)$")
					if goc then
						kq[goc] = kq[goc] or { khung = {} }
						table.insert(kq[goc].khung, { t = tonumber(luc), b = b })
					else
						kq[k] = b
					end
				end
			end
			for _, b in kq do
				if b.khung then
					table.sort(b.khung, function(x, y)
						return x.t < y.t
					end)
				end
			end
		elseif not a.model:GetAttribute("MoHinh3D_DaDung") and a.model:FindFirstChild("MoHinh3D") then
			return nil -- vỏ 3D chưa dựng xong: lần sau đọc lại
		end
		a._suaTay = kq
	end
	return a._suaTay and a._suaTay[khoa] or nil
end
-- hoạt hình Roblox đang chạy trên người này (để chọn phần bù)
local function khoaNen(a): string?
	if a._coDang or a._tay then
		return nil
	end
	for ten, t in a.tracks or {} do
		if ten ~= a.base and t.IsPlaying and a._suaTay and a._suaTay["@" .. ten] then
			return "@" .. ten
		end
	end
	if a.base == nil or a.base == "idle" then
		return if a._songViet then nil else "@nghi"
	end
	return "@" .. a.base
end

local function gocCF(b: any): CFrame
	return CFrame.new(b.doi or Vector3.zero) * CFrame.Angles(math.rad(b[1]), math.rad(b[2]), math.rad(b[3]))
end
-- phần bù của một khớp lúc này
local function buKhop(a, khoa: string, bu: any, ten: string): CFrame?
	if not bu.khung then
		return bu[ten] and gocCF(bu[ten])
	end
	if not table.find(TEN_SUA, ten) then
		return nil
	end
	local ds = bu.khung
	local tr = a.tracks and a.tracks[khoa:sub(2)]
	local t = if tr then tr.TimePosition else 0
	local i = 1
	while i < #ds and ds[i + 1].t <= t do
		i += 1
	end
	local x, y = ds[i], ds[math.min(i + 1, #ds)]
	local c = gocCF(x.b[ten])
	return if y.t > x.t then c:Lerp(gocCF(y.b[ten]), math.clamp((t - x.t) / (y.t - x.t), 0, 1)) else c
end

-- độ trễ (giây) của từng khớp khi vào dáng: thân -> vai/cổ -> khuỷu -> cổ tay (đuôi chuyển động)
local TRE_KHOP = {
	Neck = 0.025, LeftShoulder = 0.03, RightShoulder = 0.03, ["Left Shoulder"] = 0.03, ["Right Shoulder"] = 0.03,
	LeftElbow = 0.06, RightElbow = 0.06, LeftWrist = 0.085, RightWrist = 0.085,
	LeftKnee = 0.03, RightKnee = 0.03, LeftAnkle = 0.05, RightAnkle = 0.05,
}
local CHAN = { LeftHip = true, RightHip = true, LeftKnee = true, RightKnee = true, LeftAnkle = true, RightAnkle = true }
-- đặt dáng: các khớp không nhắc tới trở về tư thế gốc
local function dang(a, tuThe: { [string]: { number } }?, tg: number?, kieu: Enum.EasingStyle?)
	local thay = tuThe and TAY_CO_KHOP.thay and (TAY_CO_KHOP :: any).thay[tostring(a.model:GetAttribute("PH_MaVo"))]
	tuThe = thay and thay[tuThe] or tuThe
	local k = khop(a)
	local dat = {}
	for ngan, g in tuThe or {} do
		dat[TEN_KHOP[ngan] or ngan] = g
	end
	a._chan = dat.LeftHip ~= nil or dat.RightHip ~= nil or dat.LeftKnee ~= nil or dat.RightKnee ~= nil
	-- tay = "khoanh" | "bung": dáng tay tính theo thân; nhân vật không đủ khớp (R6) thì dùng góc vt/vp/kt/kp ghi kèm
	local tay = tuThe and (tuThe :: any).tay
	local phu = tuThe and (tuThe :: any).phu -- cử động nhỏ cộng thêm (cổ tay gãi, thân rung) trên dáng đã dò
	local kq = nil
	if tay then
		a._tayLuu = a._tayLuu or {}
		if a._tayLuu[tay] == nil then
			a._tayLuu[tay] = tayDaDo(a.model, tay) or tinhTayThan(a.model, tay) or false
		end
		kq = a._tayLuu[tay] or nil
	end
	a._tay = kq or nil
	if kq then
		a._tayKq = kq
		a._tayTg = math.max(0.05, tg or 0.2)
		for ten in kq do
			dat[ten] = nil
		end
	end
	local sua = if tuThe and not kq then suaTay(a, khoaDang(tuThe)) else nil
	if sua then
		for ten, g in sua do
			dat[ten] = g
		end
	end
	local coDo = type(a.model:GetAttribute("PH_MaVo")) == "string" -- bộ 3D có khớp: tay không vọt lố, để không quệt vào thân
	local deuTay = sua ~= nil or a._suaTruoc -- dáng đã dò: hai tay đi cùng nhịp, không vọt lố, để không quệt vào thân
	a._suaTruoc = sua ~= nil
	a._dangSo = (a._dangSo or 0) + 1
	local so = a._dangSo
	local t0 = tg or 0.2
	for ten, j in k do
		local g = dat[ten]
		-- xoay trong hệ toạ độ của phần cha (đúng cho cả R15 lẫn R6)
		local cf = if g
			then CFrame.new(j.goc.Position + ((g :: any).doi or Vector3.zero)) * CFrame.Angles(math.rad(g[1] or 0), math.rad(g[2] or 0), math.rad(g[3] or 0)) * (phu and phu[ten] or CFrame.identity) * j.goc.Rotation
			else j.goc
		if j.o[j.p] ~= cf then
			-- vào dáng: bật nhanh, hơi vượt rồi dội lại (Back Out) cho động tác "có lực" như kênh gốc;
			-- về tư thế thường: êm (Sine)
			local st = kieu or (if (sua and sua[ten]) or (g and TAY_BU[ten] and coDo) then Enum.EasingStyle.Quad elseif g then Enum.EasingStyle.Back else Enum.EasingStyle.Sine)
			local hg = if g and not kieu then Enum.EasingDirection.Out else Enum.EasingDirection.InOut
			-- chuyển động kế tiếp (overlap): thân dẫn trước, vai theo sau, khuỷu/cổ tay trễ thêm một nhịp
			-- như roi quất -> động tác mềm và có trọng lượng, không cứng đồng loạt như rô-bốt
			local tre = (if deuTay and j.bu then 0.03 else TRE_KHOP[ten] or 0) * math.clamp(t0 / 0.2, 0.5, 1.5)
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
		{ LeftShoulder = { 62, 0, -34 }, RightShoulder = { 62, 0, 34 }, LeftElbow = { 72, 0, 0 }, RightElbow = { 72, 0, 0 } }, -- tay lên hai bên má (không che mặt)
	},
	cuoi = {
		{ LeftShoulder = { 140, 0, -40 }, RightShoulder = { 140, 0, 40 }, LeftElbow = { 15, 0, 0 }, RightElbow = { 15, 0, 0 } }, -- giơ chữ V
		{ RightShoulder = { 158, 0, 34 }, RightElbow = { 22, 0, 0 } }, -- đấm lên trời
		{ LeftShoulder = { 45, 0, -25 }, RightShoulder = { 45, 0, 25 }, LeftElbow = { 30, 0, 0 }, RightElbow = { 30, 0, 0 } },
	},
	buon = {
		{ LeftShoulder = { 42, 0, -10 }, RightShoulder = { 42, 0, 10 }, LeftElbow = { 92, 0, 0 }, RightElbow = { 92, 0, 0 } }, -- ôm ngực (không che mặt)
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
		local c = a._cuChi
		if c then
			a._cuChi = suaTay(a, "cc|" .. khoaDang({ vt = c.LeftShoulder or { 0, 0, -7 }, vp = c.RightShoulder or { 0, 0, 7 },
				kt = c.LeftElbow or { 10 }, kp = c.RightElbow or { 10 } })) or c
		end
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
	local bs = suaTay(a, "@song") -- bộ áo dày: tay buông xa thân hơn một chút
	if bs then
		for _, ten in { "LeftShoulder", "RightShoulder", "LeftElbow", "RightElbow" } do
			local v = goc6[ten]
			for i = 1, 3 do
				v[i] += bs[ten][i]
			end
		end
	end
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
	RunService.PreSimulation:Connect(function(dt)
		if not C or not C.dienVien then
			return
		end
		for _, a in C.dienVien do
			local k = type(a) == "table" and a._khop
			if k and a.model.Parent then
				a._tayW = math.clamp((a._tayW or 0) + (if a._tay then dt else -dt) / (a._tayTg or 0.2), 0, 1)
				local w = a._tayW * a._tayW * (3 - 2 * a._tayW)
				local khoa = suaTay(a, "") == nil and a._suaTay and khoaNen(a)
				local bu = khoa and a._suaTay[khoa]
				local lb = math.min(1, dt * 18)
				-- 2026-12-29: đang giữ dáng có chân (ngồi, quỳ...) thì bỏ độ khuỵu chân của hoạt hình đứng nghỉ, không cộng dồn làm ống chân cắm xuống sàn
				a._chanW = math.clamp((a._chanW or 0) + (if a._chan and (a.base == nil or a.base == "idle") then dt else -dt) / 0.2, 0, 1)
				for ten, j in k do
					if a._chanW > 0 and CHAN[ten] and j.rb and not j.khop then
						local nen = j.rb.Transform
						if j.ghi and nen == j.ghi then
							nen = j.nen
						end
						j.nen = nen
						j.rb.Transform = nen:Lerp(CFrame.identity, a._chanW)
						j.ghi = j.rb.Transform
					end
					local kh = j.khop
					if kh then
						local q = j.o.Value.Rotation * j.goc.Rotation:Inverse() -- góc dáng, tính theo phần thân cha
						local nen = kh.Transform
						if j.ghi and nen == j.ghi then
							nen = j.nen -- hoạt hình nền chưa tính lại khung này: đừng nhân chồng
						end
						local g0 = j.goc.Rotation
						local b = bu and buKhop(a, khoa :: string, bu, ten)
						if b then
							j.bu = j.bu:Lerp(b, lb)
						elseif j.bu ~= CFrame.identity then
							j.bu = if gan(j.bu, CFrame.identity) then CFrame.identity else j.bu:Lerp(CFrame.identity, lb)
						end
						local moi = g0:Inverse() * CFrame.new(j.o.Value.Position - j.goc.Position) * j.bu * q * g0 * nen
						j.nen = nen
						local dt3 = w > 0 and a._tayKq and a._tayKq[ten]
						if dt3 then
							moi = moi:Lerp(g0:Inverse() * dt3 * kh.Attachment1.CFrame.Rotation, w)
						end
						kh.Transform = moi
						j.ghi = kh.Transform
					end
				end
			end
		end
	end)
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
	M.satDat(a, 0.12)
	cho(0.12)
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
	if a.trangThai ~= "nam" then
		a._namTu = nil -- cú ngã mới: máy mở khung rộng thấy trọn cú ngã (DienAnh)
	end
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
	if C.fx and C.fx.hienNguoi then
		C.fx.hienNguoi(a, tg + 0.6) -- đang ẩn vì cú máy: trả lại trước khi diễn biến mất / hiện ra
	end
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
	omBung = { tay = "bung", vt = { 50, 0, 25 }, vp = { 50, 0, -25 }, kt = { 60 }, kp = { 60 }, lung = { -20 } },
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
	ngoiXepBang = { khoa = "vt20,0,0|vp20,0,0|ht85,0,-35|hp85,0,35|gt-100,0,0|gp-100,0,0", ht = { 180, 42, -92 }, hp = { 180, -42, 92 }, gt = { -122 }, gp = { -100 }, vt = { 20 }, vp = { 20 } },
	omGoi = { ht = { 120 }, hp = { 120 }, gt = { -120 }, gp = { -120 }, vt = { 46, 0, 40 }, vp = { 46, 0, -40 }, kt = { 22 }, kp = { 22 }, dau = { -20 } },
	quy = { khoa = "vt10,0,0|vp10,0,0|gt-90,0,0|gp-90,0,0", gt = { -90 }, gp = { -90 }, ct = { -80 }, cp = { -80 }, vt = { 10 }, vp = { 10 } },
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
	thiTham = { vp = { 110, 0, -20 }, kp = { 120 }, lung = { -5, 0, 8 }, dau = { 0, 0, 12 } },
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
	-- nhân vật 3D có khớp: thay hoạt cảnh Roblox (thân to thì tay xuyên cổ, vai và giật) bằng dáng đã dò
	gaiDau = { vp = { 150, 0, 30 }, kp = { 110 }, dau = { -6, 0, -8 } },
	cheGieu = { vp = { 88, 0, 4 }, kp = { 10 }, vt = { 18, 0, -14 }, kt = { 35 }, lung = { -6 }, dau = { 4 } },
	tatMo = { vp = { 80, 0, 65 }, kp = { 25 } },
	tatVao = { vp = { 85, 0, -15 }, kp = { 15 } },
	giuMu = { vp = { 160, 0, -20 }, kp = { 100 } },
	soNguoi = { vt = { 70, 0, 25 }, vp = { 70, 0, -25 }, kt = { 120 }, kp = { 120 }, lung = { -10 }, ht = { 15 }, hp = { 15 }, gt = { -25 }, gp = { -25 } },
	hetHon = { vt = { 60, 0, -50 }, vp = { 60, 0, 50 }, kt = { 30 }, kp = { 30 }, lung = { 15 }, dau = { 15 } },
}
M.DANG = D

---------------------------------------------------------------- XE ĐIỆN MINI
-- Xe tạo trên máy người xem, chạy theo HumanoidRootPart của người lái: mọi lệnh di chuyển cũ
-- (chạy tới / đi tới ...) tự thành lái xe. Màu và số xe lấy từ mô tả bối cảnh (module XeCo do tool ghi).
D.cuoi = { ht = { 62, 0, -34 }, hp = { 62, 0, 34 }, gt = { -58 }, gp = { -58 }, vt = { 52, 0, 8 }, vp = { 52, 0, -8 }, kt = { 24 }, kp = { 24 } } -- cưỡi thú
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
	return math.max(a.caoGoc * 0.55 - 1.05, 0.3) - (if a.xe and a.xe.thu then 3.2 else 0) -- thú cưỡi: lưng cao hơn ghế xe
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
	dang(a, if xe.thu then D.cuoi else D.lai, if ngay then 0.01 else 0.25)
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
		a.xe = if ts.thu then M.taoThu(a) else taoXe(mau, mau2, ts.so)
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
	M.donDaoCu()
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
	dang(a, { tay = "khoanh", vt = { 70, 0, 30 }, vp = { 70, 0, -30 }, kt = { 90 }, kp = { 90 }, dau = { 10, 40, 0 } }, 0.3)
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
		-- người kia đã ngã / đang ngồi (vd "+ Nam > vấp ngã" chạy cùng lúc): cú ngã chính là kết quả cú đẩy,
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
	toiGan(a, dt.nguoi, 4.4)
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
	cho(0.3)
	-- lật ngửa ra (như kênh Zoomy): người xem thấy mặt choáng váng, không phải nhìn cái lưng suốt lúc nằm
	a._huong = -a._huong
	dang(a, { vt = { 0, 0, -35 }, vp = { 0, 0, 35 } }, 0.25)
	nam(a, true, 0.3)
	bay(a, "⭐", 3, "vong", 1.6, 26)
	cho(0.2)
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
	a.coMat = true -- trước đó "vắng mặt": hiện ra rồi thì máy quay phải tính tới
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
	dang(a, { tay = "khoanh", vt = { 70, 0, 30 }, vp = { 70, 0, -30 }, kt = { 95 }, kp = { 95 }, lung = { 4 }, dau = { 6 } }, 0.2)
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
---------------------------------------------------------------- ĐẠO CỤ LỚN (2026-12-25, user duyệt 32 góc máy mới)
-- quái khổng lồ, thú cưỡi, chồng hộp, dây kéo co, bàn vật tay, cổng, bảng, vật khổng lồ, khán giả: dựng bằng khối ngay lúc diễn,
-- nằm trong workspace.DaoCuLon, tự dọn khi CUT / sang bối cảnh khác / nhân vật làm việc khác. Không đụng tới map và nhân vật.
do
	local DC: { [string]: any } = {} -- [loại] = { loai, model, chu, goc, cao, dat(cf) }
	M.daoCu = DC
	local V3, rgb = Vector3.new, Color3.fromRGB
	local function thuMuc(): Instance
		local f = workspace:FindFirstChild("DaoCuLon")
		if not f then
			f = Instance.new("Folder")
			f.Name = "DaoCuLon"
			f.Parent = workspace
		end
		return f :: Instance
	end
	local function xoaDC(loai: string)
		local r = DC[loai]
		if r then
			DC[loai] = nil
			r.het = true
			r.model:Destroy()
		end
	end
	function M.donDaoCu()
		for _, loai in { "quai", "hop", "day", "ban", "cong", "bang", "vatto", "khan" } do
			xoaDC(loai)
		end
		for _, a in C.danhSach do
			a._sapDC, a._vatBay, a._bay = nil, nil, nil
		end
	end
	-- dựng model gồm nhiều khối; nhom = phần cử động riêng (tay, đầu, chân)
	local function dungMo(loai: string, a, cha: Instance?)
		local model = Instance.new("Model")
		model.Name = "DC_" .. loai
		local r: any = { loai = loai, model = model, chu = a, phan = {}, xoay = {}, truc = {}, goc = CFrame.new() }
		-- hinh: "cau" (bầu dục), "tru" (trụ, trục X), nil = hộp
		function r.khoi(size: Vector3, cf: CFrame, mau: Color3, hinh: string?, nhom: string?, vl: Enum.Material?): BasePart
			local p = Instance.new("Part")
			p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, true
			p.Size, p.Color, p.Material = size, mau, vl or Enum.Material.SmoothPlastic
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			if hinh == "cau" then
				local ms = Instance.new("SpecialMesh")
				ms.MeshType = Enum.MeshType.Sphere
				ms.Parent = p
			elseif hinh == "tru" then
				p.Shape = Enum.PartType.Cylinder
			end
			p.Parent = model
			table.insert(r.phan, { p = p, o = cf, n = nhom })
			return p
		end
		function r.dat(cf: CFrame)
			r.goc = cf
			local ds, vt = {}, {}
			for i, x in r.phan do
				ds[i] = x.p
				local o = x.o
				local xo = x.n and r.xoay[x.n]
				if xo then
					local t = r.truc[x.n] or CFrame.new()
					o = t * xo * t:Inverse() * o
				end
				vt[i] = cf * o
			end
			workspace:BulkMoveTo(ds, vt, Enum.BulkMoveMode.FireCFrameChanged)
		end
		model.Parent = cha or thuMuc()
		return r
	end
	-- chạy mỗi khung hình tới khi đạo cụ bị dọn
	local function moiKhung(r, f: (number) -> ())
		local bd = os.clock()
		local kn
		kn = RunService.Heartbeat:Connect(function()
			if r.het or not r.model.Parent then
				kn:Disconnect()
				return
			end
			local ok, e = pcall(f, os.clock() - bd)
			if not ok then
				kn:Disconnect()
				warn("[PHIM] Lỗi đạo cụ " .. r.loai .. ": " .. tostring(e))
			end
		end)
	end
	local function huong(a): Vector3
		local lv = phang(a.root.CFrame.LookVector)
		return if lv.Magnitude > 0.01 then lv.Unit else V3(0, 0, 1)
	end
	local function san(p: Vector3): number
		return M.matDat(p + V3(0, 4, 0))
	end
	-- khoảng trống tính từ người theo một hướng (tường, nhà... chặn)
	local tia = RaycastParams.new()
	tia.FilterType = Enum.RaycastFilterType.Exclude
	tia.RespectCanCollide = true
	local function trong(p: Vector3, d: Vector3, xa: number): number
		tia.FilterDescendantsInstances = M.khongPhaiNen()
		local gan = xa
		for _, y in { 1.5, 5 } do
			local kq = workspace:Raycast(p + V3(0, y, 0), d * xa, tia)
			if kq then
				gan = math.min(gan, kq.Distance)
			end
		end
		return gan
	end

	------------------------------------------------ QUÁI KHỔNG LỒ (gốc = giữa hai chân, mặt hướng -Z)
	local function taoQuai(a, co: number)
		xoaDC("quai")
		local r = dungMo("quai", a)
		local s = co
		local function k(sz, x, y, z, mau, hinh, nhom, xoay, vl)
			return r.khoi(sz * s, CFrame.new(x * s, y * s, z * s) * (xoay or CFrame.new()), mau, hinh or "cau", nhom, vl)
		end
		local tim, tims, bung, den, trang = rgb(112, 62, 178), rgb(136, 84, 205), rgb(214, 176, 245), rgb(32, 18, 48), rgb(255, 255, 255)
		local vang, sung = rgb(255, 214, 40), rgb(255, 236, 190)
		local g = function(x, y, z)
			return CFrame.Angles(math.rad(x or 0), math.rad(y or 0), math.rad(z or 0))
		end
		k(V3(7.6, 8, 6.2), 0, 5.8, 0, tim)
		k(V3(5.6, 6, 2.4), 0, 5.3, -2.2, bung)
		for _, x in { -1, 1 } do
			k(V3(2.9, 3.6, 3), x * 2, 1.9, 0, tim)
			k(V3(3.2, 1.5, 4.4), x * 2.1, 0.7, -0.7, tims)
			for i = -1, 1 do
				k(V3(0.7, 0.6, 1.1), x * 2.1 + i * 0.9, 0.5, -2.7, sung)
			end
			-- tay
			local n = if x < 0 then "tayT" else "tayP"
			r.truc[n] = CFrame.new(x * 3.5 * s, 8 * s, 0)
			k(V3(2.5, 5.6, 2.6), x * 4.5, 6, -0.3, tims, "cau", n, g(0, 0, x * 14))
			k(V3(2.9, 2.7, 2.9), x * 5.1, 3.2, -0.7, tim, "cau", n)
			for i = -1, 1 do
				k(V3(0.6, 1.3, 0.6), x * 5.1 + i * 0.85, 2.0, -1.4, sung, "cau", n, g(20))
			end
		end
		-- đầu
		r.truc.dau = CFrame.new(0, 9 * s, 0)
		k(V3(6.8, 5.6, 5.8), 0, 11, -0.5, tim, "cau", "dau")
		k(V3(4.6, 2.6, 2.2), 0, 9.8, -2.75, den, "cau", "dau")
		for i = -1.5, 1.5 do
			k(V3(0.62, 1.05, 0.5), i * 0.95, 10.55, -3.72 + math.abs(i) * 0.12, trang, "cau", "dau")
			k(V3(0.55, 0.85, 0.5), i * 0.85, 9.0, -3.62 + math.abs(i) * 0.12, trang, "cau", "dau")
		end
		for _, x in { -1, 1 } do
			k(V3(1.9, 1.9, 1), x * 1.45, 12.2, -3.0, vang, "cau", "dau", nil, Enum.Material.Neon)
			k(V3(0.75, 1.1, 0.5), x * 1.35, 12.05, -3.5, den, "cau", "dau")
			k(V3(2.4, 0.6, 0.8), x * 1.5, 13.15, -3.2, den, nil, "dau", g(0, 0, x * 20))
			k(V3(1.5, 1.6, 1.5), x * 2.6, 13.5, -0.3, sung, "cau", "dau")
			k(V3(1.1, 1.7, 1.1), x * 3.15, 14.4, -0.3, sung, "cau", "dau", g(0, 0, x * -18))
			k(V3(0.7, 1.5, 0.7), x * 3.4, 15.3, -0.3, sung, "cau", "dau")
		end
		for i, y in { 13.6, 11.5, 9, 6.4 } do
			k(V3(0.9, 2.2, 2), 0, y, if i == 1 then 1.4 elseif i == 2 then 2.4 else 3.1, vang, "cau", if i < 3 then "dau" else nil, g(-35))
		end
		r.cao = 14 * s
		r.co = s
		r.gio = 0 -- giơ tay doạ (0..1)
		r.chayNhip = 0
		DC.quai = r
		moiKhung(r, function(t)
			local nh = r.chayNhip
			local tho = math.sin(t * (if nh > 0 then 11 else 2.2))
			r._gio = (r._gio or 0) + (r.gio - (r._gio or 0)) * 0.12
			r.xoay.tayT = CFrame.Angles(math.rad(110 * r._gio + tho * (if nh > 0 then 30 else 6)), 0, math.rad(-6 - 14 * r._gio))
			r.xoay.tayP = CFrame.Angles(math.rad(110 * r._gio - tho * (if nh > 0 then 30 else 6)), 0, math.rad(6 + 14 * r._gio))
			r.xoay.dau = CFrame.Angles(math.rad(math.sin(t * 1.7) * 3), math.rad(math.sin(t * 0.9) * 4), 0)
			if r.theo then
				-- đuổi theo người: giữ khoảng cách kc, thu dần
				local q = r.theo.root.Position
				local v = phang(q - r.nen.Position)
				r.kc = math.max(r.kcMin, r.kc - 0.03)
				if v.Magnitude > r.kc then
					local p = r.nen.Position + v.Unit * (v.Magnitude - r.kc)
					p = V3(p.X, san(p), p.Z)
					r.nen = CFrame.lookAt(p, p + v)
					r.chayNhip = 1
				else
					r.chayNhip = 0
				end
			end
			local nhay = if r.chayNhip > 0 then math.abs(math.sin(t * 6)) * 0.7 * s else math.sin(t * 2.2) * 0.08 * s
			r.dat(r.nen * CFrame.new(0, nhay - (r.lun or 0), 0) * CFrame.Angles(0, 0, math.rad(math.sin(t * (if r.chayNhip > 0 then 6 else 2)) * (if r.chayNhip > 0 then 4 else 1.6))))
		end)
		return r
	end
	-- đặt quái theo hướng d từ người a, cách xa stud (chật thì quái nhỏ lại)
	local function datQuai(a, d: Vector3, xa: number)
		local p = a.root.Position
		local tot, cho = d, trong(p, d, xa + 6)
		for _, goc0 in { 20, -20, 40, -40 } do
			if cho >= xa + 5.5 then
				break
			end
			local d2 = CFrame.Angles(0, math.rad(goc0), 0) * d
			local c2 = trong(p, d2, xa + 6)
			if c2 > cho + 1 then
				tot, cho = d2, c2
			end
		end
		local co = math.clamp((cho - 2.5) / (xa + 3), 0.5, 1) * math.clamp(a.caoGoc / 3, 0.85, 1.5)
		local kc = math.min(xa, math.max(cho - 4 * co, 5))
		local r = taoQuai(a, co)
		local q = p + tot * kc
		q = V3(q.X, san(V3(q.X, p.Y, q.Z)), q.Z)
		r.nen = CFrame.lookAt(q, V3(p.X, q.Y, p.Z))
		r.dat(r.nen)
		return r
	end
	local function coQuai(a): any
		local r = DC.quai
		return if r and r.chu == a and not r.het and os.clock() - (r.luc or 0) < 1.2 then r else nil
	end
	local CB: { [string]: (any, any) -> () } = {} -- dựng trước lúc máy cắt cảnh (đạo cụ có sẵn từ khung hình đầu)
	local function chuanBi(ten: string, f)
		CB[ten] = f
	end
	local function quaiSau(a)
		local r = coQuai(a)
		if not r then
			r = datQuai(a, -huong(a), 11)
			r.luc = os.clock()
		end
		return r
	end
	chuanBi("quái hiện sau lưng", quaiSau)
	them({ "quái hiện sau lưng", "quái khổng lồ hiện sau lưng" }, "Đạo cụ lớn", "", "quái vật khổng lồ đứng sừng sững ngay sau lưng nhân vật (nhân vật chưa hay biết)", function(a)
		local r = quaiSau(a)
		r.gio = 0.5
		cho(0.6)
	end, true)
	local function quaiTruoc(a)
		local r = coQuai(a)
		if not r then
			r = datQuai(a, huong(a), 16)
			r.luc = os.clock()
		end
		return r
	end
	chuanBi("quái hiện trước mặt", quaiTruoc)
	them({ "quái hiện trước mặt", "gặp quái khổng lồ" }, "Đạo cụ lớn", "", "quái vật khổng lồ hiện ra trước mặt, nhân vật giật lùi run rẩy", function(a)
		local r = quaiTruoc(a)
		mat(a, "sohai")
		dang(a, D.hetHon, 0.12)
		r.gio = 1
		cho(0.5)
		rung(a, 0.06, 0.9)
		r.gio = 0.3
	end)
	local function quaiTroi(a)
		local r = coQuai(a)
		if not r then
			r = datQuai(a, -huong(a), 10)
			r.luc = os.clock()
			r.lun = r.cao * 1.15
			r.dat(r.nen * CFrame.new(0, -r.lun, 0))
		end
		return r
	end
	chuanBi("quái trồi lên sau lưng", quaiTroi)
	them({ "quái trồi lên sau lưng", "quái trồi lên" }, "Đạo cụ lớn", "", "quái vật khổng lồ từ từ trồi lên sau lưng nhân vật, bóng đen trùm xuống", function(a)
		local r = quaiTroi(a)
		local bd, sau = os.clock(), r.lun or 0
		while not r.het do
			local k = math.min(math.max(0, os.clock() - bd - 0.7) / 1.9, 1)
			r.lun = sau * (1 - k * k * (3 - 2 * k))
			if k >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		r.gio = 0.9
		cho(0.4)
	end, true)
	chuanBi("bị quái đuổi tới", function(a, dt)
		if DC.quai and not DC.quai.het and phang(DC.quai.nen.Position - a.root.Position).Magnitude < 22 then
			DC.quai.luc, DC.quai.chu = os.clock(), a
			return
		end
		-- quái đứng phía sau hướng sắp chạy
		local d = if dt.diem then phang(dt.diem - a.root.Position) else huong(a)
		d = if d.Magnitude > 1 then d.Unit else huong(a)
		local r = datQuai(a, -d, 14)
		r.luc = os.clock()
	end)
	them({ "bị quái đuổi tới", "bị quái đuổi về" }, "Đạo cụ lớn", "nơi", "hoảng hốt bỏ chạy tới một nơi, quái vật khổng lồ rượt sát phía sau", function(a, dt)
		CB["bị quái đuổi tới"](a, dt)
		local r = DC.quai
		mat(a, "sohai")
		if r then
			r.kc, r.kcMin, r.theo, r.gio = 13, 9, a, 0.7
		end
		if dt.ten then
			pcall(C.diToi, a, dt.ten, 14, "run")
		end
		if r then
			r.theo, r.chayNhip = nil, 0
		end
	end)
	them({ "quái biến mất", "quái bỏ đi" }, "Đạo cụ lớn", "", "quái vật khổng lồ tan biến trong làn khói", function(a)
		local r = DC.quai
		if r then
			pcall(C.khoi, r.nen.Position + V3(0, 4, 0))
			xoaDC("quai")
		end
		cho(0.3)
	end, true)

	------------------------------------------------ CHỒNG HỘP TRÊN ĐẦU
	local function gocDinh(a): number
		-- đỉnh đầu (cả tóc, mũ) so với tâm đầu, đo lúc tay chưa giơ
		local cao = a.head.Size.Y / 2
		for _, p in a.model:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency < 0.9 and p:FindFirstAncestorWhichIsA("Accessory") then
				cao = math.max(cao, p.Position.Y + p.Size.Y / 2 - a.head.Position.Y)
			end
		end
		return math.min(cao, a.head.Size.Y * 1.3 + 0.6)
	end
	local function hopDau(a)
		local r = DC.hop
		if r and r.chu == a then
			return r
		end
		xoaDC("hop")
		r = dungMo("hop", a)
		local s = math.clamp(a.caoGoc / 3, 0.8, 1.5)
		local y = 0
		for i, x in { { 4.6, rgb(196, 132, 72) }, { 3.7, rgb(224, 70, 70) }, { 2.8, rgb(60, 140, 235) } } do
			local c = x[1] * s
			local xo = CFrame.Angles(0, math.rad(i * 9 - 14), 0)
			r.khoi(V3(c, c * 0.8, c), CFrame.new(0, y + c * 0.4, 0) * xo, x[2] :: Color3, nil, "h" .. i)
			r.khoi(V3(c * 1.03, c * 0.82, c * 0.16), CFrame.new(0, y + c * 0.4, 0) * xo, rgb(255, 226, 120), nil, "h" .. i)
			r.khoi(V3(c * 0.16, c * 0.82, c * 1.03), CFrame.new(0, y + c * 0.4, 0) * xo, rgb(255, 226, 120), nil, "h" .. i)
			y += c * 0.8
		end
		r.cao = y
		r.dinh = gocDinh(a) + 0.15
		DC.hop = r
		moiKhung(r, function(t)
			local lac = math.sin(t * 3)
			for i = 1, 3 do
				r.xoay["h" .. i] = CFrame.Angles(0, 0, math.rad(lac * i * 1.1))
			end
			local p = a.head.Position
			r.dat(CFrame.new(p.X, p.Y + r.dinh + math.sin(t * 9) * 0.05, p.Z) * CFrame.lookAt(Vector3.zero, huong(a)))
		end)
		return r
	end
	chuanBi("đội chồng hộp", hopDau)
	them({ "đội chồng hộp", "đội khối hộp", "vác chồng hộp" }, "Đạo cụ lớn", "", "hai tay gồng đỡ chồng hộp cao ngất trên đầu, lảo đảo", function(a)
		a._dcTam = "hop"
		hopDau(a)
		mat(a, "sohai")
		dang(a, { vt = { 172, 0, -14 }, vp = { 172, 0, 14 }, ht = { 14, 0, -12 }, hp = { 14, 0, 12 }, gt = { -22 }, gp = { -22 } }, 0.2)
		cho(0.2)
		lacLu(a, 4, 0.5, 3)
	end, true)

	------------------------------------------------ HAI NGƯỜI: kéo co, vật tay
	-- a đứng đúng cách b một quãng kc, hai người quay mặt vào nhau
	local function doiMatCach(a, b, kc: number)
		local pb = b.root.Position
		local v = phang(a.root.Position - pb)
		local d = if v.Magnitude > 0.5 then v.Unit else huong(b)
		if math.abs(v.Magnitude - kc) > 0.4 then
			local tot = d
			for _, g0 in { 0, 40, -40, 80, -80, 140 } do
				local d2 = CFrame.Angles(0, math.rad(g0), 0) * d
				if trong(pb, d2, kc + 1.5) > kc + 1 then
					tot = d2
					break
				end
			end
			local q = pb + tot * kc
			q = V3(q.X, san(V3(q.X, pb.Y, q.Z)), q.Z)
			pcall(C.diChuyen, a, q, 14, "run")
		end
		quayVe(a, pb)
		quayVe(b, a.root.Position)
	end
	local function tayGiua(a): Vector3
		local t, p = a.model:FindFirstChild("LeftHand"), a.model:FindFirstChild("RightHand")
		if t and p then
			return ((t :: BasePart).Position + (p :: BasePart).Position) / 2
		end
		return a.root.Position + huong(a) * 1.4 + V3(0, 0.6, 0)
	end
	chuanBi("kéo co với", function(a, dt)
		a._sapDC = { loai = "day", ban = dt.nguoi, luc = os.clock() }
	end)
	them({ "kéo co với", "kéo co", "kéo dây với" }, "Đạo cụ lớn", "Tên", "hai người ngả người kéo co bằng sợi dây thừng", function(a, dt)
		local b = dt.nguoi
		if not b then
			return
		end
		M.datLai(b)
		doiMatCach(a, b, 10)
		xoaDC("day")
		local r = dungMo("day", a)
		r.nguoi2 = b
		local day = r.khoi(V3(1, 0.34, 0.34), CFrame.new(), rgb(214, 170, 104), "tru", nil, Enum.Material.Fabric)
		local co = r.khoi(V3(0.5, 0.7, 0.7), CFrame.new(), rgb(230, 40, 40), "tru")
		DC.day = r
		a._dcTam, b._dcTam = "day", "day"
		local the = { vt = { 44, 0, 34 }, vp = { 38, 0, -34 }, kt = { 16 }, kp = { 20 }, lung = { 16 }, ht = { 28 }, hp = { -12 }, gt = { -14 }, gp = { -8 } }
		mat(a, "quyettam")
		mat(b, "tucgian")
		dang(a, the, 0.2)
		dang(b, the, 0.2)
		local ga, gb = goc(a), goc(b)
		moiKhung(r, function()
			local p1, p2 = tayGiua(a), tayGiua(b)
			local d = (p2 - p1).Unit
			local d1, d2 = p1 - d * 1.6, p2 + d * 1.6
			local cf = CFrame.lookAt((d1 + d2) / 2, d2) * CFrame.Angles(0, math.pi / 2, 0)
			day.Size = V3((d2 - d1).Magnitude, 0.34, 0.34)
			day.CFrame = cf
			co.CFrame = cf
		end)
		local bd = os.clock()
		while os.clock() - bd < 2.6 and not r.het do
			local g = math.sin((os.clock() - bd) * 4) * 0.45
			a.root.CFrame = ga * CFrame.new(0, 0, g)
			b.root.CFrame = gb * CFrame.new(0, 0, -g)
			RunService.Heartbeat:Wait()
		end
	end, true)
	chuanBi("vật tay với", function(a, dt)
		a._sapDC = { loai = "ban", ban = dt.nguoi, luc = os.clock() }
	end)
	them({ "vật tay với", "vật tay" }, "Đạo cụ lớn", "Tên", "hai người gồng tay vật nhau qua mặt bàn", function(a, dt)
		local b = dt.nguoi
		if not b then
			return
		end
		M.datLai(b)
		doiMatCach(a, b, 5)
		xoaDC("ban")
		local r = dungMo("ban", a)
		r.nguoi2 = b
		local s = math.clamp(a.caoGoc / 3, 0.8, 1.4)
		r.khoi(V3(3.6, 0.35, 2.2) * s, CFrame.new(0, 2.35 * s, 0), rgb(182, 112, 58), nil, nil, Enum.Material.WoodPlanks)
		for _, x in { -1, 1 } do
			for _, z in { -1, 1 } do
				r.khoi(V3(0.32, 2.2, 0.32) * s, CFrame.new(x * 1.5 * s, 1.1 * s, z * 0.8 * s), rgb(130, 76, 38), nil, nil, Enum.Material.Wood)
			end
		end
		DC.ban = r
		local pa, pb = a.root.Position, b.root.Position
		local giua = (pa + pb) / 2
		giua = V3(giua.X, san(giua), giua.Z)
		r.dat(CFrame.lookAt(giua, V3(pb.X, giua.Y, pb.Z)))
		a._dcTam, b._dcTam = "ban", "ban"
		mat(a, "quyettam")
		mat(b, "tucgian")
		local the = { vp = { 54, 0, -6 }, kp = { 34 }, vt = { 48, 0, 14 }, kt = { 30 }, lung = { -14 }, dau = { 6 } }
		dang(a, the, 0.2)
		dang(b, the, 0.2)
		cho(0.25)
		for i = 1, 5 do
			local n = if i % 2 == 0 then 9 else -9
			dang(a, { vp = { 54, 0, -6 + n }, kp = { 34 }, vt = { 48, 0, 14 }, kt = { 30 }, lung = { -14, 0, n * 0.6 }, dau = { 6 } }, 0.3)
			dang(b, { vp = { 54, 0, -6 - n }, kp = { 34 }, vt = { 48, 0, 14 }, kt = { 30 }, lung = { -14, 0, -n * 0.6 }, dau = { 6 } }, 0.3)
			cho(0.42)
		end
	end, true)

	------------------------------------------------ CỔNG, BẢNG, VẬT KHỔNG LỒ
	local function datTruoc(a, r, x: number, z: number, quay: number)
		local f = huong(a)
		local p = a.root.Position + f * z + V3(-f.Z, 0, f.X) * x -- x dương = bên phải nhân vật
		p = V3(p.X, san(V3(p.X, a.root.Position.Y, p.Z)), p.Z)
		r.dat(CFrame.lookAt(p, p + f) * CFrame.Angles(0, math.rad(quay), 0))
	end
	local function chuLen(p: BasePart, matP: Enum.NormalId, noiDung: string, mau: Color3, tam: number)
		local g = Instance.new("SurfaceGui")
		g.Face = matP
		g.LightInfluence = 0
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 60
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.fromScale(0.5, 0.5)
		t.Size = UDim2.fromScale(tam, tam)
		t.Text = noiDung
		t.TextScaled, t.TextWrapped = true, true
		t.Font = Enum.Font.FredokaOne
		t.TextColor3 = mau
		t.Parent = g
		g.Parent = p
	end
	local function congTruoc(a)
		local r = DC.cong
		if r and r.chu == a then
			return r
		end
		xoaDC("cong")
		r = dungMo("cong", a)
		for _, x in { -1, 1 } do
			for i = 0, 4 do
				r.khoi(V3(1.5, 2, 1.5), CFrame.new(x * 5.4, 1 + i * 2, 0), if i % 2 == 0 then rgb(230, 45, 45) else rgb(255, 255, 255))
			end
			r.khoi(V3(2.3, 0.6, 2.3), CFrame.new(x * 5.4, 0.3, 0), rgb(60, 60, 70))
			r.khoi(V3(2, 2, 2), CFrame.new(x * 5.4, 11.6, 0), rgb(255, 210, 50), "cau")
		end
		local bien = r.khoi(V3(9.4, 2.4, 0.8), CFrame.new(0, 9.4, 0), rgb(35, 90, 220))
		for i = 0, 11 do
			for j = 0, 1 do
				r.khoi(V3(0.8, 0.5, 0.86), CFrame.new(-4.4 + i * 0.8, 10.95 + j * 0.5, 0), if (i + j) % 2 == 0 then rgb(20, 20, 20) else rgb(255, 255, 255))
			end
		end
		chuLen(bien, Enum.NormalId.Front, "ĐÍCH", rgb(255, 240, 90), 0.9)
		chuLen(bien, Enum.NormalId.Back, "ĐÍCH", rgb(255, 240, 90), 0.9)
		DC.cong = r
		datTruoc(a, r, 0, math.clamp(trong(a.root.Position, huong(a), 12) - 2, 6, 9), 0)
		return r
	end
	chuanBi("cổng đích hiện ra", congTruoc)
	them({ "cổng đích hiện ra", "cổng hiện ra" }, "Đạo cụ lớn", "", "cổng đích sọc đỏ trắng dựng lên trước mặt nhân vật", function(a)
		congTruoc(a)
		dang(a, D.tayV, 0.2)
		cho(1.2)
	end)
	local function bangTruoc(a, dt)
		local r = DC.bang
		if r and r.chu == a and os.clock() - (r.luc or 0) < 1.2 then
			return r
		end
		xoaDC("bang")
		r = dungMo("bang", a)
		r.khoi(V3(7, 4.6, 0.3), CFrame.new(0, 4.3, 0), rgb(150, 92, 44), nil, nil, Enum.Material.Wood)
		local m = r.khoi(V3(6.5, 4.1, 0.1), CFrame.new(0, 4.3, 0.2), rgb(34, 92, 62))
		for _, x in { -1, 1 } do
			r.khoi(V3(0.35, 4.4, 0.35), CFrame.new(x * 2.7, 1.6, -0.35) * CFrame.Angles(math.rad(-8), 0, 0), rgb(120, 72, 34), nil, nil, Enum.Material.Wood)
		end
		chuLen(m, Enum.NormalId.Back, if dt and dt.chu then dt.chu else "?", rgb(255, 255, 255), 0.86)
		DC.bang = r
		r.luc = os.clock()
		datTruoc(a, r, -3.6, 2.4, 0) -- mặt chữ (Back) quay về phía nhân vật và máy
		return r
	end
	chuanBi("viết bảng", bangTruoc)
	them({ "viết bảng", "chỉ bảng" }, "Đạo cụ lớn", "chữ", "viết một dòng chữ ngắn lên tấm bảng lớn", function(a, dt)
		local r = bangTruoc(a, dt)
		quayVe(a, r.goc.Position)
		for i = 1, 3 do
			dang(a, { vp = { 108 + (i % 2) * 20, 0, -6 + (i % 2) * 16 }, kp = { 18 }, dau = { 4 } }, 0.16)
			cho(0.2)
		end
		-- viết xong quay mặt ra phía khán giả, tay chỉ vào bảng
		if r.goc.Position ~= Vector3.zero and not r.het then
			quayVe(a, a.root.Position - r.goc.LookVector * 10)
			local benPhai = (r.goc.Position - a.root.Position):Dot(a.root.CFrame.RightVector) > 0
			dang(a, if benPhai then { vp = { 0, 0, 96 }, vt = { 0, 0, -12 } } else { vt = { 0, 0, -96 }, vp = { 0, 0, 12 } }, 0.18)
			cho(1.4)
		end
	end, true)
	local function vatTo(a, loai: string)
		local r = DC.vatto
		if r and r.chu == a and r.kieu == loai then
			return r
		end
		xoaDC("vatto")
		r = dungMo("vatto", a)
		r.kieu = loai
		if loai == "trung" then
			r.khoi(V3(6, 7.8, 6), CFrame.new(0, 3.8, 0), rgb(255, 214, 92), "cau")
			for i = 0, 11 do
				local g1, y = i * 2.4, 1.6 + (i * 1.9) % 4.6
				local R = 3 * math.sqrt(math.max(0, 1 - ((y - 3.8) / 3.9) ^ 2)) * 0.95
				r.khoi(V3(1.3, 1.5, 1.3), CFrame.new(math.sin(g1) * R, y, math.cos(g1) * R), rgb(255, 122, 60), "cau")
			end
		else
			r.khoi(V3(5.6, 4.8, 5.6), CFrame.new(0, 2.4, 0), rgb(226, 50, 70))
			r.khoi(V3(6.1, 1.3, 6.1), CFrame.new(0, 5.2, 0), rgb(240, 74, 92))
			r.khoi(V3(1, 5.9, 6.2), CFrame.new(0, 2.96, 0), rgb(255, 216, 70))
			r.khoi(V3(6.2, 5.9, 1), CFrame.new(0, 2.96, 0), rgb(255, 216, 70))
			for _, x in { -1, 1 } do
				r.khoi(V3(2.4, 1.5, 1.2), CFrame.new(x * 1.2, 6.5, 0) * CFrame.Angles(0, 0, math.rad(x * 24)), rgb(255, 216, 70), "cau")
			end
		end
		DC.vatto = r
		local f = huong(a)
		local phai = V3(-f.Z, 0, f.X)
		local ben = if trong(a.root.Position, phai, 9) >= trong(a.root.Position, -phai, 9) then 1 else -1
		datTruoc(a, r, ben * 5.8, 0.4, 0)
		return r
	end
	for _, x in { { "trung", "trứng khổng lồ hiện ra" }, { "qua", "hộp quà khổng lồ hiện ra" } } do
		chuanBi(x[2], function(a)
			vatTo(a, x[1])
		end)
	end
	them({ "trứng khổng lồ hiện ra" }, "Đạo cụ lớn", "", "quả trứng vàng cao hơn đầu người hiện ra ngay bên cạnh", function(a)
		vatTo(a, "trung")
		mat(a, "ngacnhien")
		dang(a, D.tayV, 0.15)
		cho(1.2)
	end)
	them({ "hộp quà khổng lồ hiện ra" }, "Đạo cụ lớn", "", "hộp quà to hơn người hiện ra ngay bên cạnh", function(a)
		vatTo(a, "qua")
		mat(a, "ngacnhien")
		dang(a, D.tayV, 0.15)
		cho(1.2)
	end)

	------------------------------------------------ KHÁN GIẢ HAI BÊN LỐI ĐI (người khối vuông kiểu Roblox)
	local AO = { rgb(230, 60, 60), rgb(60, 130, 235), rgb(70, 185, 90), rgb(250, 180, 50), rgb(170, 90, 210), rgb(255, 130, 170), rgb(50, 190, 190) }
	local function khanGia(a)
		local r = DC.khan
		if r and r.chu == a then
			return r
		end
		xoaDC("khan")
		r = dungMo("khan", a)
		r.nguoi = {}
		local f = huong(a)
		local phai = V3(-f.Z, 0, f.X)
		local p0 = a.root.Position
		local dai = math.min(trong(p0, f, 24) - 2, 20)
		r.dai = dai
		for i = 0, 5 do
			local z = 2.5 + i * 3.2
			if z > dai then
				break
			end
			for _, x in { -1, 1 } do
				local p = p0 + f * z + phai * (x * 4.6)
				local y = san(V3(p.X, p0.Y, p.Z))
				local ban = math.abs(y - (p0.Y - a.caoGoc)) > 2 or trong(p0 + f * z, phai * x, 6) < 5.8
				for _, b in C.danhSach do
					if b.coMat and not b._an and phang(b.root.Position - p).Magnitude < 2.6 then
						ban = true
					end
				end
				if not ban then
					local da = rgb(245, 205, 48)
					local n = "n" .. #r.nguoi
					local co = CFrame.lookAt(V3(p.X, y, p.Z), V3(p0.X, y, p0.Z) + f * (z + 3.4))
					local ao = AO[(#r.nguoi * 3) % #AO + 1]
					local khoi = #r.phan
					r.khoi(V3(2, 2, 1), CFrame.new(0, 3, 0), ao, nil, n)
					local d = r.khoi(V3(1.3, 1.3, 1.3), CFrame.new(0, 4.66, 0), da, nil, n)
					local toc = AO[(#r.nguoi * 5 + 2) % #AO + 1]:Lerp(rgb(40, 26, 20), 0.75)
					r.khoi(V3(1.46, 0.5, 1.46), CFrame.new(0, 5.25, 0.05), toc, nil, n)
					r.khoi(V3(1.46, 1.1, 0.4), CFrame.new(0, 4.85, 0.58), toc, nil, n)
					local fm = Instance.new("Decal")
					fm.Texture, fm.Face = "rbxasset://textures/face.png", Enum.NormalId.Front
					fm.Parent = d
					for _, q in { -1, 1 } do
						r.khoi(V3(0.7, 2, 0.7), CFrame.new(q * 1.75, 4.55, 0) * CFrame.Angles(0, 0, math.rad(q * -38)), da, nil, n)
						r.khoi(V3(0.95, 2, 0.95), CFrame.new(q * 0.5, 1, 0), rgb(50, 70, 120), nil, n)
					end
					table.insert(r.nguoi, n)
					for j = khoi + 1, #r.phan do
						r.phan[j].o = co * r.phan[j].o
					end
				end
			end
		end
		DC.khan = r
		moiKhung(r, function(t)
			for i, n in r.nguoi do
				r.xoay[n] = CFrame.new(0, math.abs(math.sin(t * 6 + i * 1.3)) * 0.8, 0)
			end
			r.dat(CFrame.new())
		end)
		return r
	end
	chuanBi("bước ra giữa khán giả", khanGia)
	them({ "bước ra giữa khán giả", "khán giả hò reo" }, "Đạo cụ lớn", "", "hai hàng khán giả nhảy reo hò hai bên lối đi, nhân vật giơ tay chào", function(a)
		khanGia(a)
		mat(a, "vui")
		dang(a, D.tayV, 0.2)
		cho(1.6)
	end, true)

	------------------------------------------------ ĐỘNG TÁC CHO GÓC MÁY MỚI
	them({ "vươn tay", "vồ tới" }, "Tư thế", "", "chồm tới vươn cả hai tay ra trước như muốn chộp lấy", function(a)
		dang(a, { vt = { 84, 0, -26 }, vp = { 72, 0, 42 }, lung = { -14 }, dau = { 12 } }, 0.14)
		cho(1.1)
	end, true)
	them({ "bị đánh bay", "bay mất hút" }, "Hài hước", "", "bị hất bay vút lên trời thành chấm sao rồi biến mất (hiện ra để quay lại)", function(a)
		local g = goc(a)
		a._bay = { goc = g, luc = os.clock() }
		mat(a, "sohai")
		dang(a, D.hetHon, 0.1)
		cho(0.35)
		pcall(C.khoi, g.Position - V3(0, 2, 0))
		chu(a, "VÚT!", VANG, 260)
		local lui, phai = -g.LookVector, g.RightVector
		local bd = os.clock()
		while true do
			local k = math.min((os.clock() - bd) / 1.5, 1)
			local q = 1 - (1 - k) * (1 - k)
			a.root.CFrame = CFrame.new(g.Position + lui * 34 * q + phai * 3 * q + V3(0, 21 * q, 0)) * g.Rotation
				* CFrame.Angles(math.rad(-65 * q), 0, math.rad(170 * k))
			if k >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		bay(a, "✨", 1, "len", 0.8, 70)
		anHien(a, false, 0.12)
		a._an = true
		cho(0.6)
		a.root.CFrame = g
	end, true)
	them({ "bật nhảy đứng hình", "đứng hình giữa không trung" }, "Thể thao", "", "bật lên cao rồi cả người khựng lại giữa không trung, sau đó mới rơi xuống", function(a)
		local g = goc(a)
		datGoc(a, g - V3(0, 0.3, 0), 0.08)
		cho(0.08)
		dang(a, { vt = { 150, 0, -46 }, vp = { 96, 0, 30 }, ht = { 62 }, gt = { -80 }, hp = { -24 }, gp = { -30 }, dau = { 8 } }, 0.18)
		datGoc(a, g + V3(0, 3.6, 0), 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		cho(2.8)
		datGoc(a, g, 0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		cho(0.28)
		pcall(C.khoi, g.Position - V3(0, 2.5, 0))
	end)

	------------------------------------------------ CƯỠI THÚ (dùng chung bộ điều khiển xe: đi tới, chạy tới đều được)
	M.taoThu = function(a)
		local r = dungMo("thu", a, thuMucXe())
		r.model.Name = "Thu"
		local bang = {
			{ rgb(250, 160, 50), rgb(255, 235, 200), rgb(130, 70, 25) }, { rgb(84, 176, 92), rgb(226, 246, 190), rgb(40, 96, 52) },
			{ rgb(88, 150, 235), rgb(222, 240, 255), rgb(36, 74, 150) }, { rgb(214, 100, 180), rgb(255, 226, 244), rgb(120, 40, 100) },
		}
		local i = table.find(C.danhSach, a) or 1
		local m = bang[(i - 1) % #bang + 1]
		local than, nhat, dam = m[1], m[2], m[3]
		local function k(sz, x, y, z, mau, hinh, nhom, xo, vl)
			return r.khoi(sz, CFrame.new(x, y, z) * (xo or CFrame.new()), mau, hinh or "cau", nhom, vl)
		end
		k(V3(3.2, 3, 6.4), 0, 3, 0.3, than)
		k(V3(2.6, 2.2, 5.2), 0, 2.5, 0.2, nhat)
		k(V3(2, 2.6, 2.2), 0, 3.6, -2.6, than)
		r.truc.dau = CFrame.new(0, 3.8, -2.6)
		k(V3(2.7, 2.4, 2.7), 0, 4.2, -3.6, than, "cau", "dau")
		k(V3(1.8, 1.3, 1.5), 0, 3.75, -4.8, nhat, "cau", "dau")
		k(V3(0.7, 0.45, 0.4), 0, 4.1, -5.45, dam, "cau", "dau")
		for _, x in { -1, 1 } do
			k(V3(0.75, 0.9, 0.4), x * 0.72, 4.65, -4.72, rgb(255, 255, 255), "cau", "dau")
			k(V3(0.4, 0.55, 0.3), x * 0.68, 4.62, -4.92, rgb(20, 20, 25), "cau", "dau")
			k(V3(0.9, 1.1, 0.5), x * 1.05, 5.35, -3.3, dam, "cau", "dau", CFrame.Angles(0, 0, math.rad(x * -20)))
			for _, z in { -1, 1 } do
				local n = "c" .. x .. z
				r.truc[n] = CFrame.new(x * 1.05, 2.4, z * 1.9 + 0.3)
				k(V3(1.15, 2.5, 1.25), x * 1.05, 1.35, z * 1.9 + 0.3, than, "cau", n)
				k(V3(1.2, 0.6, 1.5), x * 1.05, 0.3, z * 1.9 + 0.1, dam, "cau", n)
			end
			for j = 0, 2 do
				k(V3(0.3, 1.2, 0.5), x * 1.52, 3.4, -0.6 + j * 1.3, dam, "cau")
			end
		end
		r.truc.duoi = CFrame.new(0, 3.3, 3.2)
		k(V3(0.7, 0.7, 3), 0, 3.8, 4.5, than, "cau", "duoi", CFrame.Angles(math.rad(24), 0, 0))
		k(V3(1, 1, 1.3), 0, 4.5, 5.9, dam, "cau", "duoi")
		k(V3(2.5, 0.35, 2.2), 0, 4.45, 0.6, rgb(200, 40, 50), nil)
		k(V3(2.5, 0.9, 0.35), 0, 4.75, 1.75, rgb(160, 26, 40), nil)
		local xe = { model = r.model, phan = {}, banh = {}, goc = 0, nghieng = 0, cf = CFrame.new(), thu = true }
		local truoc, nhip = nil, 0
		function xe.dat(cf: CFrame)
			local di = if truoc then phang(cf.Position - truoc).Magnitude else 0
			truoc = cf.Position
			nhip += (math.min(di * 12, 1) - nhip) * 0.15
			xe.cf = cf
			local t = os.clock()
			for _, x in { -1, 1 } do
				for _, z in { -1, 1 } do
					r.xoay["c" .. x .. z] = CFrame.Angles(math.rad(math.sin(t * 13 + (if x * z > 0 then 0 else math.pi)) * 34 * nhip), 0, 0)
				end
			end
			r.xoay.dau = CFrame.Angles(math.rad(math.sin(t * 2.4) * 3 + math.sin(t * 13) * 4 * nhip), 0, 0)
			r.xoay.duoi = CFrame.Angles(0, math.rad(math.sin(t * 4) * 16), 0)
			r.dat(cf * CFrame.Angles(math.rad(xe.nghieng), 0, 0))
		end
		return xe
	end
	local function lenThu(a)
		if a.trenXe and a.xe and a.xe.thu then
			return
		end
		if a.trenXe then
			M.xuongXe(a, true)
		end
		if a.xe and not a.xe.thu then
			a.xe.model:Destroy()
			a.xe = nil
		end
		M.lenXe(a, false, { thu = true })
	end
	chuanBi("cưỡi thú", function(a)
		a._sapDC = { loai = "thu", luc = os.clock() }
	end)
	chuanBi("cưỡi thú tới", CB["cưỡi thú"])
	them({ "cưỡi thú", "nhảy lên lưng thú" }, "Xe", "", "nhảy lên lưng con thú cưỡi của mình", function(a)
		lenThu(a)
	end, true)
	them({ "cưỡi thú tới", "cưỡi thú đến", "cưỡi thú về" }, "Xe", "nơi", "cưỡi thú phi nước đại tới một nơi hoặc tới cạnh một người", function(a, dt)
		lenThu(a)
		if dt.ten then
			laiToi(a, dt.ten, 19)
		end
	end, true)
	them({ "xuống thú", "nhảy xuống khỏi thú" }, "Xe", "", "nhảy xuống khỏi lưng thú", function(a)
		M.xuongXe(a)
	end)

	-- làm việc khác thì cất đạo cụ đang dùng (dây, bàn, chồng hộp)
	M.catDaoCu = function(a)
		local l = a._dcTam
		if not l then
			return
		end
		a._dcTam = nil
		local r = DC[l]
		if r and (r.chu == a or r.nguoi2 == a) then
			for _, x in { r.chu, r.nguoi2 } do
				if x ~= a and x and x._dcTam == l then
					x._dcTam = nil
					task.spawn(M.datLai, x)
				end
			end
			xoaDC(l)
		end
	end
	-- DienAnh gọi TRƯỚC khi cắt cảnh: nhóm lệnh sắp diễn cần đạo cụ nào thì dựng ngay
	M.chuanBi = function(a, x, dt)
		local f = CB[x.goc1]
		if f then
			f(a, dt)
		end
	end
end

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
	M.catDaoCu(a)
	if a.trenXe then
		-- đang lái xe: giữ tư thế ngồi lái, độ cao ghế
		dang(a, if a.xe and a.xe.thu then D.cuoi else D.lai, 0.15)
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

-- bỏ chữ nối thừa trước tên người: "ôm lấy Bảo", "bắt tay với Hoa"
local function trimDu(s: string): string
	s = s:gsub("^%s+", ""):gsub("%s+$", "")
	for _, noi in { "voi ", "lay ", "cho ", "vao ", "khoi ", "cung " } do
		if s:sub(1, #noi) == noi then
			s = s:sub(#noi + 1)
		end
	end
	return s
end

-- hành động vốn dùng hoạt cảnh Roblox: nhân vật 3D có khớp diễn bằng dáng đã dò (2026-12-27: hoạt cảnh làm tay xuyên cổ, vặn, giật)
local function coKhop(a): boolean
	local s = a.model:GetAttribute("PH_SuaTay")
	return type(s) == "string" and s ~= ""
end
local function dangPhu(a, d, phu, tg: number)
	local g = table.clone(d)
	g.phu = phu
	dang(a, g, tg)
	cho(tg)
end
-- bộ có vuốt dài: áp tay lên má thì vuốt chọc vào mắt, nên đổi sang ôm đầu

-- KÍNH THÁO RỜI: chỉ nhân vật có kính là bộ phận riêng; người khác bỏ qua. Trạng thái giữ tới khi có lệnh ngược lại.
local function kinh(a, deo: boolean)
	if not a.model:FindFirstChild("Vo_Kinh") or (a.model:GetAttribute("PH_BoKinh") ~= true) == deo then
		return
	end
	dang(a, D.chaoQuanDoi, 0.22)
	cho(0.24)
	pcall(C.KhuonMat.kinh, a.model, deo)
	cho(0.3)
end
them({ "bỏ kính", "tháo kính", "gỡ kính", "bỏ kính ra", "tháo kính ra", "bỏ kính xuống" }, "Tư thế", "", "đưa tay tháo kính, lộ đôi mắt (chỉ nhân vật có kính tháo rời)", function(a)
	kinh(a, false)
end)
them({ "đeo kính", "đeo kính vào", "đeo lại kính", "đeo kính lên", "đeo kính lại" }, "Tư thế", "", "đeo kính trở lại (chỉ nhân vật có kính tháo rời)", function(a)
	kinh(a, true)
end)
local RIENG: { { any } } = {
	{ { "gai dau" }, function(a)
		dang(a, D.gaiDau, 0.25)
		cho(0.3)
		for i = 1, 8 do
			dangPhu(a, D.gaiDau, { RightWrist = CFrame.Angles(math.rad(if i % 2 == 0 then 8 else -8), 0, 0) }, 0.11)
		end
	end },
	{ { "che gieu", "chi cuoi" }, function(a)
		dang(a, D.cheGieu, 0.22)
		cho(0.28)
		for i = 1, 8 do
			dangPhu(a, D.cheGieu, { Waist = CFrame.Angles(math.rad(if i % 2 == 0 then 3 else -3), 0, 0) }, 0.12)
		end
	end, nil, true },
	{ { "chong nanh" }, function(a)
		dang(a, D.tayChongHong, 0.25)
		cho(0.6)
	end, true },
	{ { "om mat" }, function(a)
		dang(a, D.omMat, 0.25)
		rung(a, 0.05, 0.9)
	end, true },
	{ { "run so", "run ray", "lui lai" }, function(a)
		dang(a, D.soNguoi, 0.2)
		rung(a, 0.12, 1)
	end, true },
}
-- cú tát (DaoDien gọi): true = đã diễn bằng dáng dò sẵn
function M.tat(a): boolean
	if not C or not coKhop(a) or a.trenXe or a._haThap then
		return false
	end
	songTat(a)
	task.spawn(function()
		dang(a, D.tatMo, 0.14)
		local so = a._dangSo
		task.wait(0.17)
		if a._dangSo ~= so then
			return
		end
		dang(a, D.tatVao, 0.1)
		so = a._dangSo
		task.wait(0.4)
		if a._dangSo == so then
			dang(a, nil, 0.25)
		end
	end)
	return true
end

local CAN_XUONG = {}
for _, t in { "ngồi khóc", "ôm gối", "quỳ gối", "nằm ăn vạ", "nấp", "ngất xỉu", "ngã ngửa", "đi đi lại lại", "vấp ngã",
	"trượt chân", "lăn ra cười", "ngồi phịch xuống", "lùi lại từ từ" } do
	CAN_XUONG[t] = true
end

function M.lam(a, k: string, goc0: string, chiChuanBi: boolean?): boolean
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
				elseif x.can == "chữ" then
					-- chữ tự do (viết bảng): lấy nguyên văn có dấu, tối đa 40 ký tự
					local tu = goc0:gsub("^%s+", ""):split(" ")
					dt.chu = table.concat(tu, " ", #x.k:split(" ") + 1)
					if utf8.len(dt.chu) and utf8.len(dt.chu) > 40 then
						dt.chu = dt.chu:sub(1, utf8.offset(dt.chu, 41) - 1)
					end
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
			if a.trenXe and x.nhom ~= "Xe" and not chiChuanBi
				and (x.nhom == "Tư thế" or x.nhom == "Thể thao" or x.can == "Tên" or CAN_XUONG[x.goc1]) then
				M.xuongXe(a)
			end
			if chiChuanBi then
				M.chuanBi(a, x, dt)
				return true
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
	if coKhop(a) and not a.trenXe and not chiChuanBi then
		for _, r in RIENG do
			for _, ten in r[1] do
				if k == ten or k:sub(1, #ten + 1) == ten .. " " then
					a._dangLam = true
					songTat(a)
					M.datLai(a)
					if a.base ~= "idle" and a.base ~= nil then
						pcall(C.nen, a, "idle")
					end
					if r[4] then
						bay(a, "HA HA", 3, "len", 0.9, 40)
					end
					local ok, e = pcall(r[2], a)
					a._dangLam = false
					if not ok then
						warn("[PHIM] Lỗi hành động '" .. goc0 .. "': " .. tostring(e))
					end
					if not r[3] then
						dang(a, nil, 0.25)
						cho(0.2)
					end
					return true
				end
			end
		end
	end
	-- hành động do DaoDien diễn (gãi đầu, chế giễu, ăn mừng...): nhả dáng đang giữ (chắp tay, khoanh tay) để hai dáng không trộn
	if not chiChuanBi and a._coDang and not a._haThap and not a.trenXe then
		dang(a, nil, 0.15)
	end
	return false
end

function M.khoiTao(ctx)
	C = ctx
	batSong()
end

return M
