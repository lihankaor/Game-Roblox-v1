-- Plugin "Phim Huyền": nạp dự án phim từ tool (python phimtool.py phuc-vu ...) vào Roblox Studio
-- Tool chạy ở máy bạn, cổng 127.0.0.1:8787. Plugin chỉ đọc dữ liệu từ địa chỉ đó.
local HttpService = game:GetService("HttpService")
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

-- Studio (từ 12/2026) chặn plugin gọi thẳng IP riêng như 127.0.0.1 ("private/reserved IP"),
-- nhưng vẫn cho gọi tên "localhost" (Rojo cũng dùng cách này). Thử localhost trước, giữ địa chỉ nào chạy được.
local CAC_DIA_CHI = { "http://localhost:8787", "http://127.0.0.1:8787" }
local DIA_CHI = CAC_DIA_CHI[1]
-- số phiên bản plugin: tool so với bản nó cần, plugin cũ (Studio chưa mở lại) thì tool báo rõ thay vì chờ mãi
local PLUGIN_BAN = 6

local toolbar = plugin:CreateToolbar("Phim Huyền")
local nutNap = toolbar:CreateButton("PhimHuyenNap", "Nạp kịch bản, giọng đọc và nhân vật từ tool", "rbxassetid://4458901886", "Nạp phim")
nutNap.ClickableWhenViewportHidden = true

local dangNap = false

-- cửa sổ nhỏ báo trạng thái (để không phải mở Output)
local cuaSo = plugin:CreateDockWidgetPluginGuiAsync("PhimHuyenTrangThai",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, true, 420, 170, 300, 120))
cuaSo.Title = "Phim Huyền"
local chu = Instance.new("TextLabel")
chu.Size = UDim2.fromScale(1, 1)
chu.BackgroundColor3 = Color3.fromRGB(30, 30, 36)
chu.TextColor3 = Color3.new(1, 1, 1)
chu.Font = Enum.Font.GothamMedium
chu.TextSize = 15
chu.TextWrapped = true
chu.TextXAlignment = Enum.TextXAlignment.Left
chu.TextYAlignment = Enum.TextYAlignment.Top
local dem = Instance.new("UIPadding")
dem.PaddingLeft, dem.PaddingRight, dem.PaddingTop = UDim.new(0, 12), UDim.new(0, 12), UDim.new(0, 10)
dem.Parent = chu
chu.Parent = cuaSo

local nhatKy = {}
local function hien(dong: string, loi: boolean?)
	table.insert(nhatKy, (if loi then "❌ " else "• ") .. dong)
	while #nhatKy > 7 do
		table.remove(nhatKy, 1)
	end
	chu.Text = table.concat(nhatKy, "\n")
	cuaSo.Enabled = true
end

local function bao(...)
	print("[Phim Huyền]", ...)
	hien(table.concat({ ... }, " "))
end

local function layJson(duongDan: string)
	local ok, kq = pcall(function()
		return HttpService:GetAsync(DIA_CHI .. duongDan, true)
	end)
	if not ok then
		-- địa chỉ đang dùng không gọi được: thử các địa chỉ còn lại, chạy được thì giữ luôn
		for _, dc in CAC_DIA_CHI do
			if dc ~= DIA_CHI then
				local ok2, kq2 = pcall(function()
					return HttpService:GetAsync(dc .. duongDan, true)
				end)
				if ok2 then
					DIA_CHI = dc
					return HttpService:JSONDecode(kq2)
				end
			end
		end
		return nil, kq
	end
	return HttpService:JSONDecode(kq)
end

-- ===== bộ phim: các script + sân quay mà tool cần có trong place =====
-- place Phim Huyen gốc tự gửi bộ này lên tool; place mới / máy khác chưa có thì tự tải từ tool về cài,
-- không đứng chờ mãi ở RS:WaitForChild("PhimHuyen")
local function choBoPhim(ten: string): Instance?
	if ten == "PhimHuyen" then
		return RS
	elseif ten == "TuDungPhim" then
		return game:GetService("ServerScriptService")
	elseif ten == "ChayPhim" then
		return game:GetService("StarterPlayer"):FindFirstChildOfClass("StarterPlayerScripts")
	elseif ten == "TaoNhanVat" then
		return SS
	elseif ten == "PhimTruong" then
		return workspace
	end
	return nil
end
local TEN_BO_PHIM = { "PhimHuyen", "TuDungPhim", "ChayPhim", "TaoNhanVat", "PhimTruong" }

local function boPhimDangCo(): ({ Instance }, { string })
	local co, thieu = {}, {}
	for _, ten in TEN_BO_PHIM do
		local cha = choBoPhim(ten)
		local x = cha and cha:FindFirstChild(ten)
		if x then
			table.insert(co, x)
		else
			table.insert(thieu, ten)
		end
	end
	return co, thieu
end

local function damBaoBoPhim(): Instance
	local _, thieu = boPhimDangCo()
	if #thieu == 0 then
		return RS:FindFirstChild("PhimHuyen") :: Instance
	end
	hien("Place này chưa có bộ phim Phim Huyền (" .. table.concat(thieu, ", ") .. "): đang tải từ tool về cài...")
	local ok, chuoi = pcall(function()
		return HttpService:GetAsync(DIA_CHI .. "/bo-phim", true)
	end)
	if not ok or #chuoi < 100 or chuoi:sub(1, 1) == "{" then
		error("Place này chưa có bộ phim Phim Huyền, và tool chưa có bản để cài. Trên máy gốc: mở place Phim Huyen "
			.. "(tool tự lưu bộ phim vào thư mục Tool\\bo_phim) rồi chép lại thư mục Tool sang máy này.", 0)
	end
	local Ser = game:GetService("SerializationService")
	local Enc = game:GetService("EncodingService")
	local ds = Ser:DeserializeInstancesAsync(Enc:Base64Decode(buffer.fromstring(chuoi)))
	local daCai = {}
	for _, x in ds do
		local cha = choBoPhim(x.Name)
		if cha and not cha:FindFirstChild(x.Name) then
			x.Parent = cha
			table.insert(daCai, x.Name)
		else
			x:Destroy()
		end
	end
	local _, conThieu = boPhimDangCo()
	if #conThieu > 0 then
		error("Cài bộ phim chưa đủ, còn thiếu: " .. table.concat(conThieu, ", "), 0)
	end
	print("[Phim Huyền] Đã cài bộ phim vào place này: " .. table.concat(daCai, ", ") .. ". Nhớ Ctrl+S để lưu place.")
	hien("Đã cài bộ phim vào place này (" .. table.concat(daCai, ", ") .. "). Nhớ Ctrl+S để lưu.")
	return RS:FindFirstChild("PhimHuyen") :: Instance
end

-- chữ ký bộ phim (bỏ KichBan/ThoiLuong vì đổi theo từng phim)
local function kyBoPhim(co: { Instance }): string
	local h, n = 5381, 0
	local function bam(s: string)
		for i = 1, #s do
			h = (h * 33 + string.byte(s, i)) % 4294967291
		end
	end
	for _, goc in co do
		local ds = goc:GetDescendants()
		table.insert(ds, 1, goc)
		for _, d in ds do
			n += 1
			bam(d.Name .. "|" .. d.ClassName .. ";")
			if d:IsA("LuaSourceContainer") and d.Name ~= "KichBan" and d.Name ~= "ThoiLuong" then
				bam((d :: any).Source)
			end
		end
		task.wait()
	end
	return string.format("%x-%d", h, n)
end

-- place gốc (có đủ bộ phim) gửi bản mới nhất lên tool; tool chỉ nhận từ đúng place đã tạo ra bộ đó
local dangGuiBo = false
local function guiBoPhim()
	if dangGuiBo then
		return
	end
	local co, thieu = boPhimDangCo()
	if #thieu > 0 then
		return
	end
	dangGuiBo = true
	pcall(function()
		local tt = HttpService:JSONDecode(HttpService:GetAsync(DIA_CHI .. "/bo-phim-tt", true))
		local place = tostring(game.PlaceId)
		if tt.place and tt.place ~= place then
			return
		end
		local ky = kyBoPhim(co)
		if tt.ky == ky then
			return
		end
		local Ser = game:GetService("SerializationService")
		local Enc = game:GetService("EncodingService")
		local chuoi = buffer.tostring(Enc:Base64Encode(Ser:SerializeInstancesAsync(co)))
		HttpService:PostAsync(DIA_CHI .. "/bo-phim-len?ky=" .. ky .. "&place=" .. place .. "&ten="
			.. HttpService:UrlEncode(game.Name), chuoi, Enum.HttpContentType.TextPlain)
		print("[Phim Huyền] Đã lưu bộ phim của place này vào tool (Tool\\bo_phim)")
	end)
	dangGuiBo = false
end

-- chuỗi Lua dài an toàn: chọn số dấu = không trùng trong nội dung
local function chuoiDai(s: string): string
	local n = 2
	while s:find("]" .. string.rep("=", n) .. "]", 1, true) do
		n += 1
	end
	local e = string.rep("=", n)
	return "[" .. e .. "[\n" .. s .. "\n]" .. e .. "]"
end

local function mauRGB(t): Color3?
	if typeof(t) == "table" and #t == 3 then
		return Color3.fromRGB(t[1], t[2], t[3])
	end
	return nil
end

-- hồ sơ JSON trong kho -> cfg cho ServerStorage.TaoNhanVat
local function doiCfg(nv)
	local n = nv.ngoai_hinh or {}
	local cfg = {
		skin = mauRGB(n.skin),
		body = n.body,
		hair = n.hair, hat = n.hat, face = n.face, neck = n.neck,
		shoulders = n.shoulders, front = n.front, back = n.back, waist = n.waist,
		shirt = n.shirt, pants = n.pants,
		scale = n.scale,
		mat = n.mat,
		layered = {},
	}
	for _, it in n.layered or {} do
		local loai = (Enum.AccessoryType :: any)[it[2]]
		if loai then
			table.insert(cfg.layered, { it[1], loai })
		else
			warn("[Phim Huyền] Loại đồ không đúng: " .. tostring(it[2]) .. " của " .. nv.ten)
		end
	end
	return cfg
end

-- dữ liệu mô hình 3D trong diễn viên (MoHinh3D dựng lúc Play): thay khi tool gửi bản khác, bỏ khi nhân vật hết mô hình
local function capNhatMoHinh(m: Instance, nv: any)
	local cuMH = m:FindFirstChild("MoHinh3D")
	if not nv.mo_hinh_3d then
		if cuMH then
			cuMH:Destroy()
			bao("Bỏ mô hình 3D của " .. nv.ten)
		end
		return
	end
	if cuMH and cuMH:GetAttribute("Bam") == nv.mo_hinh_bam then
		return
	end
	if cuMH then
		cuMH:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "MoHinh3D"
	f:SetAttribute("Bam", nv.mo_hinh_bam)
	local s: string = nv.mo_hinh_3d
	local CO = 150000
	local i, n = 1, 0
	while i <= #s do
		n += 1
		local sv = Instance.new("StringValue")
		sv.Name = string.format("Phan%03d", n)
		sv.Value = string.sub(s, i, i + CO - 1)
		sv.Parent = f
		i += CO
	end
	f:SetAttribute("SoPhan", n)
	f.Parent = m
	bao(string.format("Nạp mô hình 3D cho %s (%d KB)", nv.ten, math.floor(#s / 1024)))
end

local function napNhanVat(ds)
	local TaoNhanVat = require(SS:WaitForChild("TaoNhanVat"):Clone())
	local dv = workspace:FindFirstChild("DienVien")
	if not dv then
		dv = Instance.new("Folder")
		dv.Name = "DienVien"
		dv.Parent = workspace
	end
	local soMoi = 0
	for _, nv in ds do
		local bam = HttpService:JSONEncode({ nv.ngoai_hinh, nv.bo_mat })
		local cu = dv:FindFirstChild(nv.ten)
		local attrs = {
			LanX = nv.lan_x or 0,
			MauTen = mauRGB(nv.mau_ten) or Color3.new(1, 1, 1),
			CfgHash = bam,
		}
		if cu and cu:GetAttribute("CfgHash") == bam then
			for k, v in attrs do
				cu:SetAttribute(k, v)
			end
		else
			bao("Dựng nhân vật " .. nv.ten .. "...")
			local ok, loi = pcall(function()
				local m
				if cu then
					m = TaoNhanVat.thay(nv.ten, doiCfg(nv))
				else
					local x = nv.lan_x or 0
					local cf = CFrame.lookAt(Vector3.new(x, 0, -5), Vector3.new(x, 0, -10))
					m = TaoNhanVat.tao(nv.ten, doiCfg(nv), cf, {})
					m.Parent = dv
				end
				for k, v in attrs do
					m:SetAttribute(k, v)
				end
			end)
			if ok then
				soMoi += 1
			else
				warn("[Phim Huyền] Lỗi dựng " .. nv.ten .. ": " .. tostring(loi))
				hien("Lỗi dựng " .. nv.ten .. ": " .. tostring(loi), true)
			end
		end
		-- mô hình 3D từ file .obj: lưu dữ liệu lưới trong diễn viên, khi Play module MoHinh3D dựng lưới
		local m = dv:FindFirstChild(nv.ten)
		if m then
			capNhatMoHinh(m, nv)
			-- kho biểu cảm anime riêng (tool vẽ theo tính cách): ảnh nén, khi Play KhuonMat dựng lên mặt
			local cuBC = m:FindFirstChild("BieuCam")
			if not nv.bieu_cam_bam then
				if cuBC then
					cuBC:Destroy()
				end
			elseif not cuBC or cuBC:GetAttribute("Bam") ~= nv.bieu_cam_bam then
				local bc, loiBC = layJson("/bieu-cam?ten=" .. HttpService:UrlEncode(nv.ten))
				if not bc then
					warn("[Phim Huyền] Không lấy được biểu cảm của " .. nv.ten .. ": " .. tostring(loiBC))
				else
					if cuBC then
						cuBC:Destroy()
					end
					local f = Instance.new("Folder")
					f.Name = "BieuCam"
					f:SetAttribute("Bam", bc.bam)
					f:SetAttribute("Co", bc.co)
					if bc.atlas then -- tấm ghép đã tải lên Roblox: chỉ cần mã ảnh
						f:SetAttribute("AnhNgam", bc.atlas.ngam)
						f:SetAttribute("AnhNoi", bc.atlas.noi)
						f:SetAttribute("Cot", bc.cot)
						f:SetAttribute("O", bc.o)
						f:SetAttribute("ThuTu", bc.thu_tu)
					end
					-- từng mặt là 1 ảnh riêng -> KhuonMat dán bằng Decal (bám sát bề mặt đầu)
					for k, cap in (bc.mat or {}) do
						f:SetAttribute("D_" .. k, cap[1] .. "," .. cap[2])
					end
					local so, kb = 0, 0
					local mucMieng = bc.muc or { "ngam", "noi" }
						for k, cap in (bc.anh or {}) do
						for i, kieu in mucMieng do
							local sv = Instance.new("StringValue")
							sv.Name = k .. "_" .. kieu
							sv.Value = cap[i]
							sv.Parent = f
							kb += #cap[i]
						end
						so += 1
					end
					f.Parent = m
					if bc.atlas then
						bao("Nạp 32 biểu cảm cho " .. nv.ten .. " (ảnh đã tải lên Roblox)")
					else
						bao(string.format("Nạp %d biểu cảm cho %s (%d KB)", so, nv.ten, math.floor(kb / 1024)))
					end
				end
			end
		end
	end
	return soMoi
end

-- vẽ lại mặt mọi diễn viên NGAY trong màn Edit: KhuonMat kiểm tra lại ảnh mặt có thật trong thư mục Studio
-- (Studio tự cập nhật sang thư mục mới -> dấu cũ bị xoá, rơi về bộ mặt chung), xoá mặt cũ còn sót ngoài đầu
-- (SurfaceGui "Mat" trong model -> 2 mặt chồng nhau / mặt lơ lửng). -> số mặt đã vẽ
local function veLaiMat(): number
	local soMat = 0
	pcall(function()
		local goc = RS:FindFirstChild("PhimHuyen")
		local km = goc and goc:FindFirstChild("KhuonMat")
		if not km then
			return
		end
		local KM = require((km :: ModuleScript):Clone()) :: any
		local dv = workspace:FindFirstChild("DienVien")
		for _, m in (if dv then dv:GetChildren() else {}) do
			local h = m:IsA("Model") and m:FindFirstChild("Head")
			-- chỉ đầu tool đã vẽ mặt (có kho, hoặc đã có "Mat"); không đụng nhân vật người dùng tự đặt
			if h and h:IsA("BasePart") and (m:FindFirstChild("BieuCam") or h:FindFirstChild("Mat") or m:FindFirstChild("Mat")) then
				KM.dat(h, h:GetAttribute("BieuCamRieng") or h:GetAttribute("BieuCam") or "binhthuong")
				soMat += 1
			end
		end
	end)
	return soMat
end

local function nap()
	if dangNap then
		return
	end
	dangNap = true
	table.clear(nhatKy)
	hien("Đang kết nối tool...")
	local goi, loi = layJson("/goi")
	if not goi then
		warn("[Phim Huyền] Không kết nối được tool: " .. tostring(loi))
		hien("Chưa kết nối được tool. Hãy mở GiaoDien.bat (thư mục Game Huyen\\Tool) rồi bấm Nạp phim lại. Lỗi: " .. tostring(loi), true)
		dangNap = false
		return
	end
	local ghi = ChangeHistoryService:TryBeginRecording("NapPhim", "Nạp phim " .. goi.du_an)
	local ok, err = pcall(function()
		local goc = damBaoBoPhim()
		-- kịch bản
		goc:WaitForChild("KichBan").Source = "return " .. chuoiDai(goi.kich_ban) .. "\n"
		-- thời lượng giọng đọc
		local tl = goc:FindFirstChild("ThoiLuong")
		if not tl then
			tl = Instance.new("ModuleScript")
			tl.Name = "ThoiLuong"
			tl.Parent = goc
		end
		local dong = { "-- độ dài (giây) giọng đọc từng câu thoại, do tool lồng tiếng tạo. Dự án: " .. goi.du_an, "return {" }
		local khoa = {}
		for k in goi.thoi_luong do
			table.insert(khoa, tonumber(k))
		end
		table.sort(khoa)
		for _, k in khoa do
			table.insert(dong, string.format("\t[%d] = %.3f,", k, goi.thoi_luong[tostring(k)]))
		end
		-- nhép miệng theo giọng thật: mỗi ký tự = mức mở miệng (1 ngậm..4 rộng) trong 1/fps giây
		if type(goi.nhep) == "table" then
			table.insert(dong, string.format("\tnhep_fps = %d,", tonumber(goi.nhep_fps) or 15))
			table.insert(dong, "\tnhep = {")
			local kn = {}
			for k in goi.nhep do
				table.insert(kn, tonumber(k))
			end
			table.sort(kn)
			for _, k in kn do
				local s = tostring(goi.nhep[tostring(k)])
				if string.match(s, "^[1-4]*$") then
					table.insert(dong, string.format("\t\t[%d] = %q,", k, s))
				end
			end
			table.insert(dong, "\t},")
		end
		table.insert(dong, "}")
		tl.Source = table.concat(dong, "\n")
		bao(string.format("Đã nạp kịch bản '%s' (%d câu có giọng đọc)", goi.du_an, #khoa))
		local soMoi = napNhanVat(goi.nhan_vat)
		-- 2026-12-23 MẤT QUẦN ÁO: quần áo 3D có SurfaceAppearance nhiều lớp (NormalMap/Roughness/Metalness) ->
		-- mỗi lần Play Studio phải tải "TexturePack" lên Roblox; quay từng shot bấm Play rất nhiều lần nên bị
		-- giới hạn (429 RESOURCE_EXHAUSTED) và quần áo hiện trong suốt. Chỉ giữ lớp màu (ColorMap) thì không cần
		-- TexturePack. Giá trị cũ cất ở thuộc tính PH_<tên lớp> để khôi phục được.
		local boLop = 0
		for _, d in workspace:GetDescendants() do
			if d:IsA("SurfaceAppearance") then
				for _, p in { "NormalMap", "RoughnessMap", "MetalnessMap" } do
					local ok, v = pcall(function()
						return (d :: any)[p]
					end)
					if ok and type(v) == "string" and v ~= "" then
						d:SetAttribute("PH_" .. p, v)
						if pcall(function()
							(d :: any)[p] = ""
						end) then
							boLop += 1
						end
					end
				end
			end
		end
		if boLop > 0 then
			bao(string.format("Đã bỏ %d lớp vân bề mặt của quần áo 3D (tránh mất quần áo khi Play nhiều lần)", boLop))
		end
		-- nhân vật mô hình 3D KHÔNG có trong phim này nhưng vẫn đứng trong place: cập nhật dữ liệu lưới
		-- (dữ liệu cũ dựng bằng EditableMesh -> Play báo lỗi bật Allow Mesh / Image APIs dù phim không dùng)
		local dvMH = workspace:FindFirstChild("DienVien")
		if dvMH and type(goi.mo_hinh_them) == "table" then
			for _, nv in goi.mo_hinh_them do
				local m = dvMH:FindFirstChild(nv.ten)
				if m then
					capNhatMoHinh(m, nv)
				end
			end
		end
		bao(string.format("Nhân vật: %d dùng trong phim, dựng mới %d", #goi.nhan_vat, soMoi))
		-- thư viện hành động + tìm đường tránh vật cản (DaoDien require module này)
		if goi.ma_hanh_dong then
			local hd = goc:FindFirstChild("HanhDong")
			if not hd then
				hd = Instance.new("ModuleScript")
				hd.Name = "HanhDong"
				hd.Parent = goc
			end
			if hd.Source ~= goi.ma_hanh_dong then
				hd.Source = goi.ma_hanh_dong
				bao("Đã cập nhật thư viện hành động")
			end
		end
		-- đạo diễn hình ảnh: tự cắt cảnh, góc máy, hiệu ứng 2D, màu phim (DaoDien require module này)
		if goi.ma_dien_anh then
			local da = goc:FindFirstChild("DienAnh")
			if not da then
				da = Instance.new("ModuleScript")
				da.Name = "DienAnh"
				da.Parent = goc
			end
			if da.Source ~= goi.ma_dien_anh then
				da.Source = goi.ma_dien_anh
				bao("Đã cập nhật đạo diễn hình ảnh")
			end
		end
		-- đạo diễn chính (diễn, đi, leo, cầm đồ, máy quay): tool gửi bản mới nhất mỗi lần Nạp
		-- (trước chỉ có trong place gốc nên máy khách không nhận được bản sửa lỗi xuyên vật)
		if goi.ma_dao_dien and #goi.ma_dao_dien > 1000 then
			local dd = goc:FindFirstChild("DaoDien")
			if not dd then
				dd = Instance.new("ModuleScript")
				dd.Name = "DaoDien"
				dd.Parent = goc
			end
			if dd.Source ~= goi.ma_dao_dien then
				if not game:GetService("ServerStorage"):FindFirstChild("DaoDien_SaoLuu_TruocTool") then
					local sl = dd:Clone()
					sl.Name = "DaoDien_SaoLuu_TruocTool"
					sl.Parent = game:GetService("ServerStorage")
				end
				dd.Source = goi.ma_dao_dien
				bao("Đã cập nhật đạo diễn (diễn, máy quay, chống xuyên vật)")
			end
		end
		-- xe của nhân vật theo mô tả bối cảnh (màu, số, ai ngồi trên xe)
		-- dựng lưới mô hình 3D (.obj) cho diễn viên khi Play (DaoDien require module này)
		if goi.ma_mo_hinh then
			local mh = goc:FindFirstChild("MoHinh3D")
			if not mh then
				mh = Instance.new("ModuleScript")
				mh.Name = "MoHinh3D"
				mh.Parent = goc
			end
			if mh.Source ~= goi.ma_mo_hinh then
				mh.Source = goi.ma_mo_hinh
				bao("Đã cập nhật bộ dựng mô hình 3D")
			end
		end
		-- khuôn mặt + kho biểu cảm anime (DaoDien, HanhDong, DienAnh require module này)
		if goi.ma_khuon_mat then
			local km = goc:FindFirstChild("KhuonMat")
			if not km then
				km = Instance.new("ModuleScript")
				km.Name = "KhuonMat"
				km.Parent = goc
			end
			if km.Source ~= goi.ma_khuon_mat then
				if not goc:FindFirstChild("KhuonMat_SaoLuu") and not km.Source:find("BieuCamRieng", 1, true) then
					local sl = km:Clone()
					sl.Name = "KhuonMat_SaoLuu"
					sl.Parent = game:GetService("ServerStorage")
				end
				km.Source = goi.ma_khuon_mat
				bao("Đã cập nhật khuôn mặt + kho biểu cảm")
			end
		end
		local xc = goc:FindFirstChild("XeCo")
		if not xc then
			xc = Instance.new("ModuleScript")
			xc.Name = "XeCo"
			xc.Parent = goc
		end
		local jsonXe = HttpService:JSONEncode(goi.xe or {})
		xc.Source = "-- xe của nhân vật (tool tạo từ mô tả bối cảnh)\nreturn game:GetService(\"HttpService\"):JSONDecode([==["
			.. jsonXe .. "]==])\n"
		local soXe = 0
		for _, ds in (goi.xe or {}) do
			soXe += #ds
		end
		if soXe > 0 then
			bao(string.format("Xe: %d xe nhân vật", soXe))
		end
		-- bối cảnh mới trong kịch bản: tool gửi bản vẽ + mã dựng, plugin tự dựng
		if goi.boi_canh and #goi.boi_canh > 0 and goi.ma_dung_canh then
			local ms = Instance.new("ModuleScript")
			ms.Name = "DungCanh"
			ms.Source = goi.ma_dung_canh
			local DungCanh = require(ms) :: any
			local tenNV = {}
			local dv = workspace:FindFirstChild("DienVien")
			for _, m in (if dv then dv:GetChildren() else {}) do
				if m:IsA("Model") then
					table.insert(tenNV, m.Name)
				end
			end
			local soCanh, thongBao = DungCanh.dung(goi.boi_canh, tenNV)
			for _, t in thongBao do
				bao(t)
			end
			if soCanh == 0 then
				bao(string.format("Bối cảnh: %d đã có sẵn", #goi.boi_canh))
			end
		end
		-- vẽ khuôn mặt NGAY trong màn Edit để không bao giờ thấy đầu trắng.
		-- Lúc Edit, KhuonMat rơi về "mặt vẽ bằng hình khối" (luôn hiện, không cần API);
		-- khi Play, HanhDong vẽ lại (anime nếu bật Allow Mesh/Image APIs).
		do
			local soMat = veLaiMat()
			if soMat > 0 then
				bao(string.format("Đã vẽ khuôn mặt cho %d nhân vật (dán sát đầu, hiện ngay trong màn dựng)", soMat))
			end
		end
	end)
	if ghi then
		ChangeHistoryService:FinishRecording(ghi, Enum.FinishRecordingOperation.Commit)
	end
	if ok then
		layJson("/xong")
		bao("XONG! Bấm Play để quay phim.")
	else
		warn("[Phim Huyền] Lỗi: " .. tostring(err))
		hien("Lỗi: " .. tostring(err), true)
	end
	dangNap = false
end

nutNap.Click:Connect(function()
	nutNap:SetActive(false)
	task.spawn(nap)
end)

-- ===== tự động: giao diện web ra lệnh, plugin tự nạp phim và tự bấm Play =====
-- chỉ chạy ở cửa sổ soạn thảo (không chạy trong lúc Play)
local RunService = game:GetService("RunService")
if RunService:IsEdit() then
	local lenhCuoi = { nap = 0, play = 0, chup = 0, sb = 0, c3d = 0 }
	-- dấu chế độ storyboard còn sót (Studio tắt giữa chừng) thì xoá, để Play thường không bị chạy chế độ chụp
	workspace:SetAttribute("PhimHuyen_Storyboard", nil)
	workspace:SetAttribute("PhimHuyen_ChiDong", nil) -- dấu quay từng cảnh còn sót: Play thường phải diễn cả phim
	-- mở Studio (có thể vừa tự cập nhật): kiểm tra & vẽ lại mặt để Play không bao giờ ra đầu trắng / mặt lơ lửng
	task.delay(8, function()
		if not dangNap then
			veLaiMat()
		end
	end)
	local dangSb = false
	local dangChup = false
	local napMap -- (khai báo trước, gán ở phần Kho map bên dưới)
	local function goiLenh(duongDan: string)
		pcall(function()
			HttpService:GetAsync(DIA_CHI .. duongDan, true)
		end)
	end
	local function batPlay(chiDong: string?)
		local ok, loi = pcall(function()
			local sts = game:GetService("StudioTestService")
			-- dấu "tool tự bấm Play": GetTestArgs ở máy chủ có lúc trả nil nên đánh dấu thêm bằng thuộc tính
			-- (Play chép workspace sang nên TuDungPhim đọc được; Play xong thì gỡ)
			workspace:SetAttribute("PhimHuyen_TuQuay", true)
			-- quay từng cảnh: "a-b" = DaoDien chỉ diễn các dòng a..b-1 của kịch bản
			workspace:SetAttribute("PhimHuyen_ChiDong", if type(chiDong) == "string" and chiDong ~= "" then chiDong else nil)
			task.spawn(function()
				pcall(function()
					sts:ExecutePlayModeAsync({ phimHuyen = true })
				end)
				workspace:SetAttribute("PhimHuyen_TuQuay", nil)
				workspace:SetAttribute("PhimHuyen_ChiDong", nil)
				goiLenh("/play-xong") -- tool chờ Play tắt hẳn rồi mới quay cảnh tiếp theo
			end)
		end)
		goiLenh("/bao-play?ok=" .. (if ok then "1" else "0") .. "&loi=" .. HttpService:UrlEncode(tostring(loi or "")))
	end
	-- dàn cảnh NGAY TRONG CHẾ ĐỘ EDIT (không bấm Play, nhân vật không diễn), dùng chung cho chụp storyboard
	-- và ô chỉnh góc máy 3D của tool. DaoDien.danCanh đặt bối cảnh, chỗ đứng, hướng nhìn, biểu cảm, góc máy
	-- của từng shot rồi gọi moiShot(dong, so, cam, dau); moiShot trả true để dừng sớm.
	-- Xong thì huỷ mọi thay đổi (ChangeHistory) + tự trả lại vị trí nhân vật, ánh sáng, máy quay như trước.
	local DUNG_SOM = "__PHIMHUYEN_DUNG_SOM__"
	local function danCanhEdit(moTa: string, moiShot: (number, number, Camera, ScreenGui) -> boolean?): (boolean, string?, number)
		local okBo, loiBo = pcall(damBaoBoPhim)
		if not okBo then
			return false, tostring(loiBo), 0
		end
		local Selection = game:GetService("Selection")
		local Lighting = game:GetService("Lighting")
		local cam = workspace.CurrentCamera
		local camCu, fovCu, kieuCu = cam.CFrame, cam.FieldOfView, cam.CameraType
		local chonCu = Selection:Get()
		Selection:Set({})
		-- ảnh chụp trạng thái để tự trả lại (phòng khi ChangeHistory không huỷ được)
		local viTri, mat = {}, {}
		local dv = workspace:FindFirstChild("DienVien")
		if dv then
			for _, m in dv:GetChildren() do
				if m:IsA("Model") then
					viTri[m] = m:GetPivot()
					local h = m:FindFirstChild("Head")
					if h and m:FindFirstChild("BieuCam") then
						mat[h] = h:GetAttribute("BieuCamRieng") or h:GetAttribute("BieuCam") or "binhthuong"
					end
				end
			end
		end
		local conWs, conLt = {}, {}
		for _, c in workspace:GetChildren() do
			conWs[c] = true
		end
		for _, c in Lighting:GetChildren() do
			conLt[c] = true
		end
		local anhSang = {}
		for _, k in { "ClockTime", "Brightness", "Ambient", "OutdoorAmbient", "FogStart", "FogEnd", "FogColor", "ExposureCompensation" } do
			anhSang[k] = (Lighting :: any)[k]
		end
		-- 4 dấu tím ở 4 góc khung nhìn: tool dò dấu để cắt đúng khung trong cửa sổ Studio
		local dau = Instance.new("ScreenGui")
		dau.Name = "PhimHuyen_DauChup"
		dau.IgnoreGuiInset = true
		dau.DisplayOrder = 1000
		dau.Enabled = false
		for _, p in { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } } do
			local d = Instance.new("Frame")
			d.BorderSizePixel = 0
			d.BackgroundColor3 = Color3.fromRGB(255, 0, 255)
			d.Size = UDim2.fromOffset(10, 10)
			d.AnchorPoint = Vector2.new(p[1], p[2])
			d.Position = UDim2.fromScale(p[1], p[2])
			d.Parent = dau
		end
		dau.Parent = game:GetService("CoreGui")
		-- khối chọn hướng nhìn của Studio (View Selector) có thể bị kéo vào giữa khung nhìn: ẩn khi chụp / giữ cảnh
		local anGui = {}
		for _, ten in { "ViewSelectorScreenGui" } do
			local sg = game:GetService("CoreGui"):FindFirstChild(ten)
			if sg and sg:IsA("ScreenGui") and sg.Enabled then
				if pcall(function()
					sg.Enabled = false
				end) then
					table.insert(anGui, sg)
				end
			end
		end
		local ghi = ChangeHistoryService:TryBeginRecording("PhimHuyenDanCanh", moTa)
		-- ẩn ký hiệu khớp xương / điểm gắn Studio vẽ đè lên nhân vật ở chế độ Edit (khi Play không có),
		-- để ảnh chụp và hình thật trong tool giống hệt lúc quay; huỷ ghi là trả lại như cũ
		local anCu = {}
		if dv then
			for _, d in dv:GetDescendants() do
				if (d:IsA("Attachment") or d:IsA("Constraint")) and (d :: any).Visible then
					anCu[d] = true
					pcall(function()
						(d :: any).Visible = false
					end)
				end
			end
		end
		local goc = RS:FindFirstChild("PhimHuyen") :: Instance
		-- bản sao riêng của bộ module: trạng thái sạch mỗi lần dàn, không đụng bản thật
		local ban = goc:Clone()
		ban.Name = "_PhimHuyen_Storyboard"
		ban.Parent = game:GetService("ServerStorage")
		local soAnh = 0
		local ok, e = pcall(function()
			local D = require(ban:WaitForChild("DaoDien")) :: any
			local vanBan = require(ban:WaitForChild("KichBan")) :: any
			assert(type(D.danCanh) == "function", "DaoDien chưa có chế độ dàn cảnh")
			soAnh = D.danCanh(vanBan, function(dong: number, so: number)
				soAnh = so
				if moiShot(dong, so, cam, dau) then
					error(DUNG_SOM, 0)
				end
			end)
		end)
		if not ok and tostring(e):find(DUNG_SOM, 1, true) then
			ok, e = true, nil
		end
		-- dọn: huỷ mọi thay đổi, rồi tự trả lại phần quan trọng
		ban:Destroy()
		dau:Destroy()
		if ghi then
			ChangeHistoryService:FinishRecording(ghi, Enum.FinishRecordingOperation.Cancel)
		end
		for _, c in workspace:GetChildren() do
			if not conWs[c] and c ~= cam and not c:IsA("Terrain") then
				pcall(c.Destroy, c)
			end
		end
		for _, c in Lighting:GetChildren() do
			if not conLt[c] then
				pcall(c.Destroy, c)
			end
		end
		for k, v in anhSang do
			pcall(function()
				(Lighting :: any)[k] = v
			end)
		end
		for m, cf in viTri do
			if m.Parent then
				pcall(m.PivotTo, m, cf)
				for _, p in m:GetDescendants() do
					if p:IsA("BasePart") then
						p.LocalTransparencyModifier = 0
					end
				end
			end
		end
		if next(mat) then
			pcall(function()
				local KM = require(goc:WaitForChild("KhuonMat"):Clone()) :: any
				for h, k in mat do
					if h.Parent then
						KM.dat(h, k)
					end
				end
			end)
		end
		for _, sg in anGui do
			pcall(function()
				sg.Enabled = true
			end)
		end
		for d in anCu do
			if d.Parent then
				pcall(function()
					(d :: any).Visible = true
				end)
			end
		end
		cam.CameraType = kieuCu
		cam.CFrame, cam.FieldOfView = camCu, fovCu
		Selection:Set(chonCu)
		return ok, (if ok then nil else tostring(e)), soAnh
	end

	local function chupStoryboard()
		if dangSb or dangNap or dangChup then
			return
		end
		if RunService:IsRunning() then
			goiLenh("/sb-het?loi=" .. HttpService:UrlEncode("Studio đang Play: bấm Stop rồi chụp lại"))
			return
		end
		dangSb = true
		hien("Đang dàn cảnh và chụp storyboard từng shot...")
		local ok, e, soAnh = danCanhEdit("Dàn cảnh storyboard (tự huỷ)", function(dong, so, cam, dau)
			cam.CameraType = Enum.CameraType.Scriptable
			dau.Enabled = true
			task.wait(0.7) -- mặt, ánh sáng, khung nhìn vẽ xong
			pcall(function()
				HttpService:GetAsync(DIA_CHI .. "/sb-anh?the=" .. HttpService:UrlEncode(dong .. "#" .. so), true)
			end)
			dau.Enabled = false
			hien(string.format("Storyboard: đã chụp %d shot...", so))
			return false
		end)
		goiLenh("/sb-het" .. (if ok then "" else "?loi=" .. HttpService:UrlEncode("dàn cảnh lỗi: " .. tostring(e))))
		hien(if ok then string.format("Đã chụp xong storyboard (%d shot)", soAnh) else "Chụp storyboard lỗi: " .. tostring(e), not ok)
		dangSb = false
	end

	-- ===== ô chỉnh góc máy 3D trong tool: gửi cảnh của một shot (khối hình gọn) để tool vẽ và xoay máy như phần mềm 3D
	-- một khối = "x y z  r00 r01 r02 r10 r11 r12 r20 r21 r22  sx sy sz  R G B  hinh  trong"
	-- hinh: 0 hộp, 1 cầu, 2 trụ (trục X), 3 nêm, 4 nêm góc, 5 lưới/khối ghép (vẽ hộp)
	local function soKhoi(p: BasePart): string
		local cf, s, c = p.CFrame, p.Size, p.Color
		local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
		local hinh = 0
		if p:IsA("Part") then
			local sh = (p :: Part).Shape
			hinh = if sh == Enum.PartType.Ball then 1 elseif sh == Enum.PartType.Cylinder then 2 else 0
		elseif p:IsA("WedgePart") then
			hinh = 3
		elseif p:IsA("CornerWedgePart") then
			hinh = 4
		elseif p:IsA("MeshPart") or p:IsA("UnionOperation") then
			hinh = 5
		end
		return string.format("%.2f %.2f %.2f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.2f %.2f %.2f %d %d %d %d %.2f",
			x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22, s.X, s.Y, s.Z,
			math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5), hinh,
			math.max(p.Transparency, p.LocalTransparencyModifier))
	end
	local function soCF(cf: CFrame): string
		local t = { cf:GetComponents() }
		for i, v in t do
			t[i] = string.format("%.3f", v)
		end
		return table.concat(t, " ")
	end
	local function xuatCanh3D(cam: Camera): any
		local dv = workspace:FindFirstChild("DienVien")
		local nv = {}
		local tam, so = Vector3.zero, 0
		for _, m in (if dv then dv:GetChildren() else {}) do
			local root = m:IsA("Model") and m:FindFirstChild("HumanoidRootPart") :: BasePart?
			local head = m:FindFirstChild("Head") :: BasePart?
			if root and head and head.LocalTransparencyModifier < 0.99 then
				local phan = {}
				for _, p in m:GetDescendants() do
					if p:IsA("BasePart") and p ~= root and p.Transparency < 0.95 and p.LocalTransparencyModifier < 0.95
						and p.Size.Magnitude < 40 then
						table.insert(phan, soKhoi(p))
					end
				end
				local mt = m:GetAttribute("MauTen")
				table.insert(nv, {
					ten = m.Name, cf = soCF(root.CFrame), phan = table.concat(phan, "\n"),
					mau = if typeof(mt) == "Color3" then { math.floor(mt.R * 255), math.floor(mt.G * 255), math.floor(mt.B * 255) } else nil,
				})
				tam += root.Position
				so += 1
			end
		end
		tam /= math.max(so, 1)
		-- vật quanh chỗ diễn (bán kính 180 stud), gần trước; tối đa 6000 khối để tool vẽ mượt
		local ds = {}
		for _, p in workspace:GetDescendants() do
			if p:IsA("BasePart") and not p:IsA("Terrain") and p.Transparency < 0.9 and not (dv and p:IsDescendantOf(dv))
				and not p:IsDescendantOf(cam) then
				local d = (p.Position - tam).Magnitude - p.Size.Magnitude / 2
				if d < 180 then
					table.insert(ds, { p, d })
				end
			end
		end
		table.sort(ds, function(a, b)
			return a[2] < b[2]
		end)
		local khoi = {}
		for i = 1, math.min(#ds, 6000) do
			khoi[i] = soKhoi(ds[i][1])
		end
		return {
			nv = nv, canh = table.concat(khoi, "\n"), so_khoi = #ds,
			cam = soCF(cam.CFrame), fov = cam.FieldOfView,
			tam = { tam.X, tam.Y, tam.Z },
		}
	end
	-- "hình thật trực tiếp": giữ nguyên cảnh đã dàn, đặt máy theo góc tool gửi (lướt mượt tới góc mới),
	-- bật 4 dấu tím để tool cắt đúng khung khi truyền hình cửa sổ Studio. Tool báo hết (đóng ô 3D / đổi shot
	-- / quá 10 giây không thấy giao diện) thì thoát, danCanhEdit huỷ mọi thay đổi.
	local function giuCanhSong(id: string, cam: Camera, dau: ScreenGui)
		cam.CameraType = Enum.CameraType.Scriptable
		dau.Enabled = true
		hien("Đang giữ cảnh cho ô Góc máy 3D trong tool (xoay máy ở tool, Studio vẽ hình thật)...")
		local dich, fovDich = cam.CFrame, cam.FieldOfView
		local het, so, loiLien = false, 0, 0
		local batDau = os.clock()
		task.spawn(function()
			while not het do
				local ok, kq = pcall(layJson, "/c3d-song?id=" .. HttpService:UrlEncode(id) .. "&so=" .. so)
				if ok and typeof(kq) == "table" then
					loiLien = 0
					if kq.het then
						het = true
						break
					end
					local c = kq.cam
					if kq.so and kq.so ~= so and typeof(c) == "table" and #c == 6 then
						so = kq.so
						local mat, nhin = Vector3.new(c[1], c[2], c[3]), Vector3.new(c[4], c[5], c[6])
						if (nhin - mat).Magnitude > 1e-3 then
							dich = CFrame.lookAt(mat, nhin)
						end
						if type(kq.fov) == "number" then
							fovDich = math.clamp(kq.fov, 5, 120)
						end
					end
					task.wait(0.12) -- tối đa ~8 lần/giây khi đang kéo
				else
					loiLien += 1
					if loiLien >= 5 then
						het = true
						break
					end
					task.wait(1)
				end
			end
		end)
		while not het and os.clock() - batDau < 1800 do
			local dt = task.wait()
			local a = 1 - math.exp(-math.min(dt, 0.1) * 16)
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = cam.CFrame:Lerp(dich, a)
			cam.FieldOfView += (fovDich - cam.FieldOfView) * a
		end
		het = true
		dau.Enabled = false
		goiLenh("/c3d-song-het?id=" .. HttpService:UrlEncode(id))
	end
	local dangC3d = false
	local function motCanh3D(): boolean
		local okV, v = pcall(layJson, "/c3d-viec")
		if not okV or typeof(v) ~= "table" or not v.id then
			return false
		end
		if RunService:IsRunning() then
			goiLenh("/c3d-het?id=" .. HttpService:UrlEncode(v.id) .. "&loi=" .. HttpService:UrlEncode("Studio đang Play: tool chưa dừng được, bấm Stop rồi thử lại"))
			return true
		end
		dangSb = true
		hien(if v.cam then "Đang chụp thử góc máy bạn chỉnh..." else "Đang dựng cảnh 3D của shot để chỉnh góc máy...")
		local daGui = false
		local ok, e = danCanhEdit("Dựng cảnh 3D để chỉnh góc máy (tự huỷ)", function(dong, _, cam, dau)
			if dong < (v.tu or 0) then
				return false
			end
			if v.cam then
				local c = v.cam
				cam.CameraType = Enum.CameraType.Scriptable
				cam.CFrame = CFrame.lookAt(Vector3.new(c[1], c[2], c[3]), Vector3.new(c[4], c[5], c[6]))
				cam.FieldOfView = v.fov or 60
				dau.Enabled = true
				task.wait(0.8)
				pcall(function()
					HttpService:GetAsync(DIA_CHI .. "/c3d-anh?id=" .. HttpService:UrlEncode(v.id), true)
				end)
				dau.Enabled = false
			else
				local du = xuatCanh3D(cam)
				du.id = v.id
				du.dong = dong
				HttpService:PostAsync(DIA_CHI .. "/c3d-len", HttpService:JSONEncode(du), Enum.HttpContentType.ApplicationJson)
				if v.song then
					daGui = true
					giuCanhSong(v.id, cam, dau)
				end
			end
			daGui = true
			return true
		end)
		if not daGui then
			goiLenh("/c3d-het?id=" .. HttpService:UrlEncode(v.id) .. "&loi=" .. HttpService:UrlEncode(
				if ok then "Studio dàn cảnh không tới được shot này (shot chưa có thoại hay hành động)" else "dàn cảnh lỗi: " .. tostring(e)))
		end
		hien(if daGui then "Xong, xem trong tool" else "Dựng cảnh 3D lỗi: " .. tostring(e), not daGui)
		dangSb = false
		return true
	end
	-- việc 3D không bị bỏ khi plugin đang bận (nạp / storyboard / chụp): chờ rảnh rồi làm hết các việc tool gửi
	local function lamCanh3D()
		if dangC3d then
			return
		end
		dangC3d = true
		local moc = os.clock()
		while (dangSb or dangNap or dangChup) and os.clock() - moc < 120 do
			task.wait(0.3)
		end
		if not (dangSb or dangNap or dangChup) then
			for _ = 1, 20 do
				local ok, coViec = pcall(motCanh3D)
				if not ok then
					dangSb = false
					warn("[PhimHuyen] dựng cảnh 3D lỗi: " .. tostring(coViec))
				end
				if ok and not coViec then
					break
				end
			end
		end
		dangC3d = false
	end
	-- chụp ảnh chân dung: dựng nhân vật cần chụp, bật Play chế độ chụp (DaoDien chạy ChupAnh thay cho phim)
	local function chupAnh()
		if dangChup or dangNap then
			return
		end
		dangChup = true
		local loi = nil
		local ok, e = pcall(function()
			local goi, l = layJson("/chup-goi")
			if not goi then
				error("không lấy được danh sách chụp: " .. tostring(l))
			end
			if #goi.ds == 0 and #(goi.map or {}) == 0 then
				return
			end
			local goc = damBaoBoPhim()
			if goi.ma_chup_anh then
				local ms = goc:FindFirstChild("ChupAnh")
				if not ms then
					ms = Instance.new("ModuleScript")
					ms.Name = "ChupAnh"
					ms.Parent = goc
				end
				if ms.Source ~= goi.ma_chup_anh then
					ms.Source = goi.ma_chup_anh
				end
			end
			local ghi = ChangeHistoryService:TryBeginRecording("ChupAnh", "Dựng nhân vật để chụp ảnh")
			if #goi.ds > 0 then
				napNhanVat(goi.nhan_vat)
			end
			-- ảnh toàn cảnh map: map chưa có trong Studio thì nạp tạm, chụp xong gỡ ra
			local ds = table.clone(goi.ds)
			local napTam = {}
			for _, v in goi.map or {} do
				local ok, _, mg, moi = pcall(napMap, v, true)
				if ok and mg then
					table.insert(ds, "@" .. v.id .. "=" .. mg.Name)
					if moi then
						table.insert(napTam, mg)
					end
				else
					warn("[Phim Huyền] Không nạp được map " .. tostring(v.ten) .. " để chụp ảnh")
				end
			end
			if ghi then
				ChangeHistoryService:FinishRecording(ghi, Enum.FinishRecordingOperation.Commit)
			end
			if #ds == 0 then
				return
			end
			hien(if #goi.ds > 0 then "Đang chụp ảnh " .. table.concat(goi.ds, ", ") .. "..." else "Đang chụp ảnh toàn cảnh map...")
			workspace:SetAttribute("PhimHuyen_ChupAnh", table.concat(ds, "|"))
			local okPlay, ePlay = pcall(function()
				game:GetService("StudioTestService"):ExecutePlayModeAsync({ phimHuyen = true, chupAnh = true })
			end)
			workspace:SetAttribute("PhimHuyen_ChupAnh", nil)
			if #napTam > 0 then
				local g2 = ChangeHistoryService:TryBeginRecording("ChupAnhMap", "Gỡ map nạp tạm để chụp ảnh")
				for _, mg in napTam do
					mg:Destroy()
				end
				if g2 then
					ChangeHistoryService:FinishRecording(g2, Enum.FinishRecordingOperation.Commit)
				end
			end
			if not okPlay then
				error("không bật được Play: " .. tostring(ePlay))
			end
		end)
		workspace:SetAttribute("PhimHuyen_ChupAnh", nil)
		if not ok then
			loi = tostring(e)
			warn("[Phim Huyền] Chụp ảnh: " .. loi)
		end
		goiLenh("/chup-het" .. (if loi then "?loi=" .. HttpService:UrlEncode(loi) else ""))
		hien(if loi then "Chụp ảnh lỗi: " .. loi else "Đã chụp xong ảnh nhân vật", loi ~= nil)
		dangChup = false
	end

	-- ===== Kho map: nạp map trong kho vào Studio, lấy map đang có trong Studio đưa vào kho =====
	local Serial = game:GetService("SerializationService")
	local Enc = game:GetService("EncodingService")
	local dangMap = false
	local chuKyStudio = ""
	local function laVatMap(c: Instance): boolean
		return not c:IsA("Terrain") and not c:IsA("Camera")
	end
	-- báo tool các vật trong workspace (chỉ gửi khi đổi)
	local function baoStudio(ep: boolean?)
		local ten = {}
		for _, c in workspace:GetChildren() do
			if laVatMap(c) then
				table.insert(ten, c.Name .. "|" .. c.ClassName .. "|" .. tostring(c:GetAttribute("KhoMap")) .. "|"
					.. tostring(c:GetAttribute("BoiCanh")))
			end
		end
		local ky = table.concat(ten, "\n")
		if ky == chuKyStudio and not ep then
			return
		end
		local ds = {}
		for _, c in workspace:GetChildren() do
			if laVatMap(c) then
				table.insert(ds, {
					ten = c.Name, lop = c.ClassName, so = #c:GetDescendants(),
					co_luoi = c:IsA("MeshPart") or c:FindFirstChildWhichIsA("MeshPart", true) ~= nil,
					kho_map = c:GetAttribute("KhoMap"), boi_canh = c:GetAttribute("BoiCanh"),
					tu_dong = c:GetAttribute("TuDong") == true,
				})
			end
		end
		local ok = pcall(function()
			HttpService:PostAsync(DIA_CHI .. "/map-studio", HttpService:JSONEncode({ ds = ds }),
				Enum.HttpContentType.ApplicationJson)
		end)
		if ok then
			chuKyStudio = ky
		end
	end
	-- sơ đồ nhìn từ trên xuống (để giao diện vẽ ảnh nhỏ của map): các khối lớn nhất, xếp theo độ cao
	local function soDo(goc: Instance)
		local phan = {}
		if goc:IsA("BasePart") then
			table.insert(phan, goc)
		end
		for _, d in goc:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 0.95 then
				table.insert(phan, d)
			end
		end
		local soVat = #phan
		local hop = {}
		for _, p in phan do
			local cf, s = p.CFrame, p.Size
			local r, u, l = cf.RightVector * s.X, cf.UpVector * s.Y, cf.LookVector * s.Z
			local w, d, a
			if math.abs(cf.UpVector.Y) > 0.97 then -- đứng thẳng: hình chữ nhật xoay quanh trục đứng
				w, d, a = s.X, s.Z, math.atan2(cf.RightVector.Z, cf.RightVector.X)
			else
				w = math.abs(r.X) + math.abs(u.X) + math.abs(l.X)
				d = math.abs(r.Z) + math.abs(u.Z) + math.abs(l.Z)
				a = 0
			end
			local tren = cf.Position.Y + (math.abs(r.Y) + math.abs(u.Y) + math.abs(l.Y)) / 2
			table.insert(hop, { p = cf.Position, w = w, d = d, a = a, tren = tren, mau = p.Color, dt = w * d })
		end
		table.sort(hop, function(x, y)
			return x.dt > y.dt
		end)
		while #hop > 1500 do
			table.remove(hop)
		end
		table.sort(hop, function(x, y)
			return x.tren < y.tren
		end)
		local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
		local function lam(v)
			return math.floor(v * 10 + 0.5) / 10
		end
		local ds = {}
		for _, h in hop do
			local rr = math.max(h.w, h.d) / 2
			x0, x1 = math.min(x0, h.p.X - rr), math.max(x1, h.p.X + rr)
			z0, z1 = math.min(z0, h.p.Z - rr), math.max(z1, h.p.Z + rr)
			table.insert(ds, { lam(h.p.X), lam(h.p.Z), lam(h.w), lam(h.d), lam(h.a), h.mau:ToHex() })
		end
		if #ds == 0 then
			return nil, soVat
		end
		return { kt = { lam(x0), lam(z0), lam(x1), lam(z1) }, h = ds }, soVat
	end
	local function guiSoDo(id: string, goc: Instance)
		local sd, soVat = soDo(goc)
		if sd then
			pcall(function()
				HttpService:PostAsync(DIA_CHI .. "/map-so-do?id=" .. HttpService:UrlEncode(id),
					HttpService:JSONEncode({ so_do = sd, so_vat = soVat }), Enum.HttpContentType.ApplicationJson)
			end)
		end
	end
	local function nhinVao(goc: Instance)
		game:GetService("Selection"):Set({ goc })
		local ok, cf, co = pcall(function()
			if goc:IsA("BasePart") then
				return goc.CFrame, goc.Size
			end
			local m = goc
			if not goc:IsA("Model") then -- Folder: đo khung bao theo vị trí các khối
				local hop = {}
				for _, d in goc:GetDescendants() do
					if d:IsA("BasePart") then
						table.insert(hop, d)
					end
				end
				local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
				for _, p in hop do
					lo, hi = lo:Min(p.Position), hi:Max(p.Position)
				end
				if #hop == 0 then
					error("rỗng")
				end
				return CFrame.new((lo + hi) / 2), hi - lo
			end
			return m:GetBoundingBox()
		end)
		if ok then
			local r = math.clamp(co.Magnitude, 30, 1500)
			workspace.CurrentCamera.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, r * 0.55, r * 0.75), cf.Position)
		end
	end
	-- giải nén LZ4 (khối dữ liệu trong file .rbxl cũ)
	local function giaiLz4(src: buffer, n: number): buffer
		local out = buffer.create(n)
		local i, o, dai = 0, 0, buffer.len(src)
		while i < dai do
			local tok = buffer.readu8(src, i)
			i += 1
			local lit = bit32.rshift(tok, 4)
			if lit == 15 then
				repeat
					local b = buffer.readu8(src, i)
					i += 1
					lit += b
				until b ~= 255
			end
			buffer.copy(out, o, src, i, lit)
			i += lit
			o += lit
			if i >= dai then
				break
			end
			local lech = buffer.readu16(src, i)
			i += 2
			local m = bit32.band(tok, 15)
			if m == 15 then
				repeat
					local b = buffer.readu8(src, i)
					i += 1
					m += b
				until b ~= 255
			end
			m += 4
			for k = 0, m - 1 do
				buffer.writeu8(out, o + k, buffer.readu8(out, o - lech + k))
			end
			o += m
		end
		return out
	end
	-- file place .rbxl (nhị phân): đổi Workspace -> Model, Terrain -> Folder để Studio nạp được như một map
	local function placeThanhMap(du: buffer): buffer
		if buffer.len(du) < 32 or buffer.readstring(du, 0, 8) ~= "<roblox!" then
			return du -- dạng XML: tool đã đổi sẵn
		end
		local phan = { buffer.readstring(du, 0, 32) }
		local o, dai = 32, buffer.len(du)
		while o + 16 <= dai do
			local ten = buffer.readstring(du, o, 4)
			local nen, goc = buffer.readu32(du, o + 4), buffer.readu32(du, o + 8)
			local het = o + 16 + (if nen > 0 then nen else goc)
			local moi
			if ten == "INST" then
				local than = buffer.create(if nen > 0 then nen else goc)
				buffer.copy(than, 0, du, o + 16, buffer.len(than))
				if nen > 0 then
					than = if buffer.readu32(than, 0) == 0xFD2FB528
						then Enc:DecompressBuffer(than, Enum.CompressionAlgorithm.Zstd)
						else giaiLz4(than, goc)
				end
				local dl = buffer.readu32(than, 4)
				local lop = buffer.readstring(than, 8, dl)
				local doiThanh = if lop == "Workspace" then "Model" elseif lop == "Terrain" then "Folder" else nil
				if doiThanh then
					local p = 8 + dl -- byte p: dấu "dịch vụ", bỏ đi cùng mảng đánh dấu phía sau
					local so = buffer.readu32(than, p + 1)
					local th = buffer.create(4 + 4 + #doiThanh + 1 + 4 + so * 4)
					buffer.writeu32(th, 0, buffer.readu32(than, 0))
					buffer.writeu32(th, 4, #doiThanh)
					buffer.writestring(th, 8, doiThanh)
					local q = 8 + #doiThanh
					buffer.writeu8(th, q, 0)
					buffer.writeu32(th, q + 1, so)
					buffer.copy(th, q + 5, than, p + 5, so * 4)
					moi = "INST" .. string.pack("<I4I4I4", 0, buffer.len(th), 0) .. buffer.tostring(th)
				end
			end
			moi = moi or buffer.readstring(du, o, het - o)
			table.insert(phan, moi)
			o = het
			if ten == "END\0" then
				break
			end
		end
		if o < dai then
			table.insert(phan, buffer.readstring(du, o, dai - o))
		end
		return buffer.fromstring(table.concat(phan))
	end
	-- khung bao các khối của một vật trong workspace
	local function khungBao(goc: Instance)
		local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
		local function them(p: BasePart)
			local h = p.Size / 2
			local cf = p.CFrame
			local r = (cf.RightVector * h.X):Abs() + (cf.UpVector * h.Y):Abs() + (cf.LookVector * h.Z):Abs()
			lo, hi = lo:Min(cf.Position - r), hi:Max(cf.Position + r)
		end
		if goc:IsA("BasePart") then
			them(goc)
		end
		for _, d in goc:GetDescendants() do
			if d:IsA("BasePart") then
				them(d)
			end
		end
		if lo.X > hi.X then
			return nil
		end
		return lo, hi
	end
	-- map mới chồng lên map khác trong Studio -> dời sang chỗ trống theo trục X (giữ nguyên độ cao)
	local function datChoTrong(goc: Instance)
		local lo, hi = khungBao(goc)
		if not lo then
			return
		end
		local chong, xMax = false, -math.huge
		for _, c in workspace:GetChildren() do
			if c ~= goc and laVatMap(c) and c.Name ~= "DienVien" then
				local a, b = khungBao(c)
				if a and (b - a).Magnitude < 20000 then
					xMax = math.max(xMax, b.X)
					if a.X < hi.X and b.X > lo.X and a.Z < hi.Z and b.Z > lo.Z and a.Y < hi.Y and b.Y > lo.Y then
						chong = true
					end
				end
			end
		end
		if not chong then
			return
		end
		local dx = xMax + 300 - lo.X
		local doi = CFrame.new(dx, 0, 0)
		if goc:IsA("PVInstance") then
			goc:PivotTo(doi * goc:GetPivot())
		else
			for _, d in goc:GetDescendants() do
				local tren, conLong = d.Parent, false
				while tren and tren ~= goc do
					if tren:IsA("PVInstance") then
						conLong = true
						break
					end
					tren = tren.Parent
				end
				if d:IsA("PVInstance") and not conLong then
					d:PivotTo(doi * d:GetPivot())
				end
			end
		end
	end
	-- phần lưới 3D (hình không phải khối hộp/trụ/cầu) của map từ file .obj: dựng EditableMesh,
	-- rồi tải lên thành mesh của tài khoản để lưu được cùng place (cần bật "Allow Local Plugins To Create Assets")
	local function dungLuoiMap(v, goc: Instance): string?
		local AS = game:GetService("AssetService")
		local chuaLuu = 0
		for i = 0, v.luoi - 1 do
			hien(("Đang dựng lưới 3D của map %s (%d/%d)..."):format(v.ten, i + 1, v.luoi))
			local k = HttpService:JSONDecode(HttpService:GetAsync(DIA_CHI .. "/map-luoi?id="
				.. HttpService:UrlEncode(v.id) .. "&i=" .. i, true))
			local em = AS:CreateEditableMesh({ FixedSize = false })
			local dinh = {}
			local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
			for j = 1, #k.v, 3 do
				local p = Vector3.new(k.v[j], k.v[j + 1], k.v[j + 2])
				lo, hi = lo:Min(p), hi:Max(p)
				table.insert(dinh, em:AddVertex(p))
			end
			local mauId = {}
			for t = 1, #k.f, 3 do
				local a, b, c = dinh[k.f[t] + 1], dinh[k.f[t + 1] + 1], dinh[k.f[t + 2] + 1]
				local mat = em:AddTriangle(a, b, c)
				local hex = k.c[(t + 2) // 3]
				local cid = mauId[hex]
				if not cid then
					cid = em:AddColor(Color3.fromHex(hex), 1)
					mauId[hex] = cid
				end
				em:SetFaceColors(mat, { cid, cid, cid })
			end
			local okLuu, noiDung = pcall(function()
				return AS:CreatePlatformContentAsync(em, Enum.AssetType.Mesh, { Name = (v.ten .. " " .. (i + 1)):sub(1, 50) })
			end)
			local mp
			if okLuu then
				mp = AS:CreateMeshPartAsync(noiDung, { CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition })
			else
				chuaLuu += 1
				mp = AS:CreateMeshPartAsync(Content.fromObject(em), { CollisionFidelity = Enum.CollisionFidelity.Default })
			end
			mp.Name = "Luoi" .. (i + 1)
			mp.Anchored = true
			mp.CFrame = CFrame.new((lo + hi) / 2) -- MeshPart đặt lưới quanh tâm khung bao
			mp.Parent = goc
			task.wait()
		end
		if chuaLuu > 0 then
			return "phần lưới 3D chưa lưu được cùng place: vào File > Studio Settings, bật Allow Local Plugins To Create Assets rồi nạp lại map"
		end
		return nil
	end
	-- imLang: chỉ nạp (để chụp ảnh), không chọn / không đưa camera tới. Trả về: thông báo, map, có phải vừa nạp mới
	napMap = function(v, imLang: boolean?)
		if v.ban_ve then
			local ms = Instance.new("ModuleScript")
			ms.Name = "DungCanh"
			ms.Source = v.ma_dung_canh
			local DungCanh = require(ms) :: any
			local tenNV = {}
			local dv = workspace:FindFirstChild("DienVien")
			for _, m in (if dv then dv:GetChildren() else {}) do
				if m:IsA("Model") then
					table.insert(tenNV, m.Name)
				end
			end
			local tt, canh, loi = DungCanh.dungMot(v.ban_ve, tenNV)
			if canh and not imLang then
				nhinVao(canh)
				pcall(DungCanh.nhin, canh) -- nền đất xa rộng 2048: nhìn theo khung bao thì map bé tí
			end
			if tt == "moi" then
				return "Đã dựng map " .. v.ten .. (if loi and #loi > 0 then " (bỏ qua " .. #loi .. " vật lỗi)" else ""), canh, true
			end
			return "Map " .. v.ten .. " đã có trong Studio", canh, false
		end
		for _, c in workspace:GetChildren() do
			if c:GetAttribute("KhoMap") == v.id then
				if not imLang then
					nhinVao(c)
				end
				if v.can_so_do then
					guiSoDo(v.id, c)
				end
				return "Map " .. v.ten .. " đã có trong Studio", c, false
			end
		end
		hien("Đang tải map " .. v.ten .. "...")
		local cac, tong = {}, 0
		for i = 0, v.so_phan - 1 do
			local chuoi = HttpService:GetAsync(DIA_CHI .. "/map-phan?id=" .. HttpService:UrlEncode(v.id) .. "&i=" .. i, true)
			local b = Enc:Base64Decode(buffer.fromstring(chuoi))
			table.insert(cac, b)
			tong += buffer.len(b)
		end
		local du = buffer.create(tong)
		local o = 0
		for _, b in cac do
			buffer.copy(du, o, b)
			o += buffer.len(b)
		end
		if v.place then
			du = placeThanhMap(du)
		end
		local okDoc, ds = pcall(function()
			return Serial:DeserializeInstancesAsync(du)
		end)
		if not okDoc then
			error("Studio không đọc được tệp map (" .. tostring(ds) .. ")")
		end
		if v.place then -- chỉ lấy phần Workspace của place, bỏ Lighting, kho script...
			local ws
			for _, x in ds do
				if not ws and x:IsA("Model") and x.Name == "Workspace" then
					ws = x
				else
					pcall(x.Destroy, x)
				end
			end
			if not ws then
				error("place này không có gì trong Workspace")
			end
			for _, c in ws:GetChildren() do
				if c:IsA("Camera") or (c:IsA("Folder") and c.Name == "Terrain" and #c:GetChildren() == 0) then
					c:Destroy()
				end
			end
			ws.Name = v.ten
			ds = { ws }
		end
		if #ds == 0 then
			error("tệp map không có gì")
		end
		local goc = ds[1]
		if #ds > 1 then
			goc = Instance.new("Model")
			goc.Name = v.ten
			for _, x in ds do
				x.Parent = goc
			end
		end
		local loiLuoi
		if (v.luoi or 0) > 0 then
			local okL, kqL = pcall(dungLuoiMap, v, goc)
			loiLuoi = if okL then kqL else "không dựng được lưới 3D (" .. tostring(kqL) .. ")"
		end
		goc:SetAttribute("KhoMap", v.id)
		goc.Parent = workspace
		datChoTrong(goc)
		if not imLang then
			nhinVao(goc)
		end
		if v.can_so_do then
			guiSoDo(v.id, goc)
		end
		if loiLuoi then
			warn("[Phim Huyền] Map " .. v.ten .. ": " .. loiLuoi)
			return "Đã nạp map " .. v.ten .. ", nhưng " .. loiLuoi, goc, true
		end
		return "Đã nạp map " .. v.ten, goc, true
	end
	local function layMap(v)
		local goc
		for _, c in workspace:GetChildren() do
			if c.Name == v.ten_vat and laVatMap(c) then
				goc = c
				break
			end
		end
		if not goc then
			error("trong Studio không còn " .. v.ten_vat)
		end
		hien("Đang lưu " .. goc.Name .. " vào kho map...")
		goc:SetAttribute("KhoMap", v.id)
		local chuoi = buffer.tostring(Enc:Base64Encode(Serial:SerializeInstancesAsync({ goc })))
		local CO = 4 * 1048576
		local n = math.max(1, math.ceil(#chuoi / CO))
		for i = 0, n - 1 do
			HttpService:PostAsync(DIA_CHI .. "/map-len?id=" .. HttpService:UrlEncode(v.id) .. "&i=" .. i .. "&n=" .. n
				.. "&ten=" .. HttpService:UrlEncode(goc.Name), chuoi:sub(i * CO + 1, (i + 1) * CO), Enum.HttpContentType.TextPlain)
		end
		guiSoDo(v.id, goc)
		return "Đã lưu " .. goc.Name .. " vào kho map"
	end
	local function lamViecMap()
		if dangMap then
			return
		end
		dangMap = true
		while dangNap or dangChup do
			task.wait(1)
		end
		while true do
			local v = layJson("/map-viec")
			if typeof(v) ~= "table" or not v.viec then
				break
			end
			local ghi = ChangeHistoryService:TryBeginRecording("KhoMap", if v.viec == "nap" then "Nạp map" else "Lưu map vào kho")
			local ok, kq = pcall(if v.viec == "nap" then napMap else layMap, v)
			if ghi then
				ChangeHistoryService:FinishRecording(ghi, Enum.FinishRecordingOperation.Commit)
			end
			if ok then
				bao(kq)
			else
				warn("[Phim Huyền] Kho map: " .. tostring(kq))
				hien("Kho map lỗi: " .. tostring(kq), true)
			end
			goiLenh("/map-xong?so=" .. tostring(v.so) .. "&ok=" .. (if ok then "1" else "0") .. "&loi="
				.. HttpService:UrlEncode(if ok then "" else tostring(kq)))
			baoStudio(true)
		end
		dangMap = false
	end

	-- báo danh sách vật trong Studio ở luồng riêng (map lớn đếm lâu, không được làm chậm vòng hỏi lệnh)
	local dangBao = false
	local function baoStudioNen()
		if dangBao then
			return
		end
		dangBao = true
		task.spawn(function()
			pcall(baoStudio)
			dangBao = false
		end)
	end

	-- vòng hỏi lệnh = nhịp kết nối với tool: chỉ hỏi và giao việc, mọi việc nặng chạy ở luồng riêng
	-- để tool luôn thấy Studio đang kết nối, kể cả lúc đang nạp phim / nạp map
	task.spawn(function()
		local nghi = 1
		local daNoi = nil
		local lanGuiBo = -1e9
		while true do
			task.wait(nghi)
			-- kèm mã place: Studio bị tắt thì tool tự mở lại đúng place này
			local ok, kq = pcall(layJson, "/lenh?place=" .. tostring(game.PlaceId) .. "&uni=" .. tostring(game.GameId) .. "&ban=" .. PLUGIN_BAN)
			if ok and typeof(kq) == "table" then
				nghi = 1.5
				if daNoi ~= true then
					daNoi = true
					print("[Phim Huyền] Đã kết nối tool (" .. DIA_CHI .. ")")
					lanGuiBo = -1e9
				end
				if os.clock() - lanGuiBo > 60 and not (dangNap or dangChup or dangSb or dangMap) then
					lanGuiBo = os.clock()
					task.spawn(guiBoPhim)
				end
				-- chỉ làm lệnh vừa ra (dưới 20 giây), bỏ qua lệnh cũ còn sót lúc mới mở Studio
				if (kq.nap or 0) > lenhCuoi.nap then
					lenhCuoi.nap = kq.nap
					if kq.nap_moi and not dangNap then
						task.spawn(nap)
					end
				end
				if (kq.play or 0) > lenhCuoi.play then
					lenhCuoi.play = kq.play
					if kq.play_moi then
						batPlay(kq.chi_dong)
					end
				end
				if (kq.sb or 0) > lenhCuoi.sb then
					lenhCuoi.sb = kq.sb
					if kq.sb_moi then
						task.spawn(chupStoryboard)
					end
				end
				if (kq.c3d or 0) > lenhCuoi.c3d then
					lenhCuoi.c3d = kq.c3d
					if kq.c3d_moi then
						task.spawn(lamCanh3D)
					end
				elseif kq.c3d_cho then -- còn việc 3D đang chờ (lệnh trước bị lỡ): làm luôn
					task.spawn(lamCanh3D)
				end
				if (kq.chup or 0) > lenhCuoi.chup then
					lenhCuoi.chup = kq.chup
					if kq.chup_moi then
						task.spawn(chupAnh)
					end
				end
				if (kq.map_hang or 0) > 0 and not dangMap then
					task.spawn(lamViecMap)
				end
				if kq.bao_studio then -- 2026-12-24: tool vừa mở lại, chưa biết Studio có map nào -> báo lại dù không đổi
					chuKyStudio = ""
				end
				baoStudioNen()
			else
				if daNoi == true then
					print("[Phim Huyền] Mất kết nối tool, đang thử nối lại...")
				end
				daNoi = false
				nghi = 2 -- tool chưa bật: 2 giây hỏi lại một lần, mở tool là nối ngay
			end
		end
	end)
elseif RunService:IsRunning() and workspace:GetAttribute("PhimHuyen_Storyboard") then
	-- ===== Play chế độ storyboard: máy khách dàn xong từng shot thì báo lên, plugin máy chủ nhờ tool chụp =====
	if RunService:IsServer() then
		local goc = RS:WaitForChild("PhimHuyen")
		local sk = goc:FindFirstChild("SbSuKien") or Instance.new("RemoteEvent")
		sk.Name = "SbSuKien"
		sk.Parent = goc
		local function ketThuc()
			pcall(function()
				game:GetService("StudioTestService"):EndTest("storyboard xong")
			end)
		end
		sk.OnServerEvent:Connect(function(nguoi, the)
			if type(the) ~= "string" then
				return
			end
			if the == "__het" then
				task.wait(0.5)
				ketThuc()
				return
			end
			pcall(function()
				HttpService:GetAsync(DIA_CHI .. "/sb-anh?the=" .. HttpService:UrlEncode(the), true)
			end)
			sk:FireClient(nguoi, the)
		end)
		-- an toàn: quá 20 phút thì tự tắt Play
		task.delay(1200, ketThuc)
	end
elseif RunService:IsRunning() and workspace:GetAttribute("PhimHuyen_ChupAnh") then
	-- ===== Play chế độ chụp ảnh chân dung =====
	if RunService:IsServer() then
		-- máy khách (ChupAnh) dựng xong khung thì gửi tên lên đây; plugin phía máy chủ nhờ tool chụp cửa sổ Studio
		-- (plugin phía máy khách không gọi HTTP được nên đi vòng qua máy chủ)
		local goc = RS:WaitForChild("PhimHuyen")
		local sk = goc:FindFirstChild("ChupAnhSuKien") or Instance.new("RemoteEvent")
		sk.Name = "ChupAnhSuKien"
		sk.Parent = goc
		sk.OnServerEvent:Connect(function(nguoi, the)
			if type(the) ~= "string" then
				return
			end
			if the == "__het" then
				pcall(function()
					HttpService:GetAsync(DIA_CHI .. "/chup-het", true)
				end)
				return
			end
			local ten = string.match(the, "^(.*)#%d+$") or the
			pcall(function()
				HttpService:GetAsync(DIA_CHI .. "/chup-anh?ten=" .. HttpService:UrlEncode(ten), true)
			end)
			sk:FireClient(nguoi, the)
		end)
		-- chụp xong (tool báo) thì tự tắt Play
		task.spawn(function()
			local t0 = os.clock()
			task.wait(3)
			while os.clock() - t0 < 1500 do -- ảnh xoay 360°: mỗi nhân vật / map ~24 ảnh
				local kq = layJson("/chup-trang-thai")
				if kq and kq.xong then
					break
				end
				task.wait(1)
			end
			task.wait(0.5)
			pcall(function()
				game:GetService("StudioTestService"):EndTest("chup xong")
			end)
		end)
	end
end

-- ===== mọi lần Play: máy khách (MoHinh3D) báo mô hình 3D dựng được hay không -> plugin máy chủ chuyển cho tool
-- (Roblox chặn EditableMesh khi Play nếu chưa bật Game Settings > Security > Allow Mesh / Image APIs:
-- nhân vật mô hình 3D lúc đó hiện thân Roblox cũ, tool phải nói cho người dùng biết cách bật)
if RunService:IsRunning() and RunService:IsServer() and not RunService:IsEdit() then
	-- nhịp Play: báo tool "Studio đang Play"; tool cần nạp / quay lại thì bảo dừng -> tự bấm Stop (không cần người bấm)
	task.spawn(function()
		local batDau = os.time()
		while true do
			local ok, kq = pcall(layJson, "/play-nhip?tu=" .. batDau)
			if ok and typeof(kq) == "table" and kq.dung then
				print("[Phim Huyền] Tool bảo dừng Play")
				pcall(function()
					game:GetService("StudioTestService"):EndTest("tool dung")
				end)
				return
			end
			task.wait(if ok and typeof(kq) == "table" then 1 else 3)
		end
	end)
	task.spawn(function()
		local goc = RS:WaitForChild("PhimHuyen", 30)
		if not goc then
			return
		end
		local sk = goc:FindFirstChild("BaoTool") or Instance.new("RemoteEvent")
		sk.Name = "BaoTool"
		sk.Parent = goc
		local daBao = {}
		sk.OnServerEvent:Connect(function(_, loai, ten, loi)
			if (loai ~= "mo_hinh_loi" and loai ~= "mo_hinh_ok") or daBao[loai] then
				return
			end
			daBao[loai] = true
			pcall(function()
				HttpService:GetAsync(DIA_CHI .. "/bao-mo-hinh?ok=" .. (if loai == "mo_hinh_ok" then "1" else "0")
					.. "&ten=" .. HttpService:UrlEncode(tostring(ten or ""))
					.. "&loi=" .. HttpService:UrlEncode(string.sub(tostring(loi or ""), 1, 300)), true)
			end)
		end)
	end)
end
