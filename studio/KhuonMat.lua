--!nocheck
-- KhuonMat: dán khuôn mặt hoạt hình lên đầu nhân vật bằng Decal (ôm sát đầu bo tròn);
-- chỉ mặt vẽ bằng hình khối (dự phòng cuối) mới dùng SurfaceGui
-- Biểu cảm gốc: binhthuong, vui, cuoi, buon, khoc, tucgian, sohai, ngacnhien, tim, nhamhiem
-- Kho biểu cảm anime riêng từng nhân vật (tool vẽ theo tính cách): dữ liệu ảnh nằm trong
-- workspace.DienVien.<tên>.BieuCam (plugin nạp), khi Play dựng thành EditableImage ngay trên máy quay.
-- File này do tool gửi vào Studio (Tool\studio\KhuonMat.lua), sửa ở tool rồi Nạp phim.

local AssetService = game:GetService("AssetService")
local ContentProvider = game:GetService("ContentProvider")
local EncodingService = game:GetService("EncodingService")
local RunService = game:GetService("RunService")

local M = {}

local BANG: any = nil
--[[BANG_BIEU_CAM]]
BANG = BANG or { ten = {}, goc = {}, nhom = {}, chop = {} }

local DEN = Color3.fromRGB(30, 25, 25)
local HONG = Color3.fromRGB(255, 120, 140)
local XANH = Color3.fromRGB(90, 180, 255)
local DO = Color3.fromRGB(230, 40, 60)
local LUOI = Color3.fromRGB(235, 90, 100)
local TRANG = Color3.new(1, 1, 1)

local function khung(parent: Instance, x: number, y: number, w: number, h: number, color: Color3?, opts: any?): Frame
	local o = opts or {}
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	f.BackgroundColor3 = color or DEN
	f.BackgroundTransparency = o.trans or 0
	f.Rotation = o.rot or 0
	f.ZIndex = o.z or 2
	if o.tron ~= false then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(o.bo or 0.5, 0)
		c.Parent = f
	end
	f.Parent = parent
	return f
end

-- Nửa vành: huong "duoi" = cười (‿), "tren" = mếu (⌒)
local function cung(parent: Instance, x: number, y: number, w: number, h: number, day: number, huong: string, z: number?)
	local clip = Instance.new("Frame")
	clip.BackgroundTransparency = 1
	clip.ClipsDescendants = true
	clip.AnchorPoint = Vector2.new(0.5, if huong == "duoi" then 0 else 1)
	clip.Position = UDim2.fromScale(x, y)
	local ch = h / 2 + 0.03
	clip.Size = UDim2.fromScale(w + 0.06, ch)
	clip.ZIndex = z or 2
	clip.Parent = parent
	local vong = Instance.new("Frame")
	vong.BackgroundTransparency = 1
	vong.AnchorPoint = Vector2.new(0.5, 0.5)
	vong.Size = UDim2.fromScale(w / (w + 0.06), h / ch)
	vong.Position = UDim2.fromScale(0.5, if huong == "duoi" then 0 else 1)
	vong.ZIndex = z or 2
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = vong
	local s = Instance.new("UIStroke")
	s.Thickness = day
	s.Color = DEN
	s.Parent = vong
	vong.Parent = clip
end

local function miengCuoiTo(g: Instance, w: number, h: number, y: number?)
	local clip = Instance.new("Frame")
	clip.BackgroundTransparency = 1
	clip.ClipsDescendants = true
	clip.AnchorPoint = Vector2.new(0.5, 0)
	clip.Position = UDim2.fromScale(0.5, y or 0.6)
	clip.Size = UDim2.fromScale(w, h / 2)
	clip.ZIndex = 2
	clip.Parent = g
	local trong = khung(clip, 0.5, 0, 1, 2, DEN, { z = 2 })
	khung(trong, 0.5, 0.82, 0.55, 0.3, LUOI, { z = 3 })
end

local function mat(g: Instance)
	for _, x in { 0.32, 0.68 } do
		local e = khung(g, x, 0.42, 0.11, 0.19, DEN)
		khung(e, 0.62, 0.3, 0.4, 0.26, TRANG, { z = 3 })
	end
end

local function matTo(g: Instance)
	for _, x in { 0.3, 0.7 } do
		local e = khung(g, x, 0.4, 0.2, 0.26, TRANG)
		local s = Instance.new("UIStroke")
		s.Thickness = 5
		s.Color = DEN
		s.Parent = e
		khung(e, 0.5, 0.5, 0.32, 0.26, DEN, { z = 3 })
	end
end

local function matNham(g: Instance)
	cung(g, 0.32, 0.46, 0.17, 0.15, 6, "tren")
	cung(g, 0.68, 0.46, 0.17, 0.15, 6, "tren")
end

local function matKhoc(g: Instance)
	khung(g, 0.32, 0.38, 0.15, 0.04, DEN, { rot = 22 })
	khung(g, 0.32, 0.46, 0.15, 0.04, DEN, { rot = -22 })
	khung(g, 0.68, 0.38, 0.15, 0.04, DEN, { rot = -22 })
	khung(g, 0.68, 0.46, 0.15, 0.04, DEN, { rot = 22 })
end

local function long(g: Instance, kieu: string, y: number?)
	local r = if kieu == "gian" then 22 elseif kieu == "buon" then -20 else 0
	khung(g, 0.31, y or 0.25, 0.18, 0.045, DEN, { rot = r })
	khung(g, 0.69, y or 0.25, 0.18, 0.045, DEN, { rot = -r })
end

local function maHong(g: Instance)
	khung(g, 0.17, 0.6, 0.14, 0.08, HONG, { trans = 0.25 })
	khung(g, 0.83, 0.6, 0.14, 0.08, HONG, { trans = 0.25 })
end

local function miengTron(g: Instance, w: number, h: number)
	local m = khung(g, 0.5, 0.74, w, h, DEN)
	khung(m, 0.5, 0.75, 0.6, 0.35, LUOI, { z = 3 })
end

local function nuocMat(g: Instance)
	khung(g, 0.27, 0.72, 0.08, 0.5, XANH, { trans = 0.1, bo = 0.4, z = 4 })
	khung(g, 0.73, 0.72, 0.08, 0.5, XANH, { trans = 0.1, bo = 0.4, z = 4 })
end

local function matTim(g: Instance)
	for _, x in { 0.3, 0.7 } do
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.fromScale(x, 0.42)
		t.Size = UDim2.fromScale(0.3, 0.3)
		t.Text = "♥"
		t.TextScaled = true
		t.Font = Enum.Font.GothamBlack
		t.TextColor3 = DO
		t.ZIndex = 3
		t.Parent = g
	end
end

local MAT: { [string]: (Instance) -> () } = {
	binhthuong = function(g)
		mat(g)
		cung(g, 0.5, 0.62, 0.3, 0.16, 6, "duoi")
	end,
	vui = function(g)
		mat(g)
		maHong(g)
		miengCuoiTo(g, 0.38, 0.3)
	end,
	cuoi = function(g)
		matNham(g)
		maHong(g)
		miengCuoiTo(g, 0.5, 0.42, 0.58)
	end,
	buon = function(g)
		long(g, "buon", 0.24)
		mat(g)
		cung(g, 0.5, 0.78, 0.28, 0.14, 6, "tren")
	end,
	khoc = function(g)
		long(g, "buon", 0.24)
		matKhoc(g)
		miengTron(g, 0.3, 0.2)
		nuocMat(g)
	end,
	tucgian = function(g)
		long(g, "gian", 0.28)
		mat(g)
		cung(g, 0.5, 0.78, 0.3, 0.14, 7, "tren")
	end,
	sohai = function(g)
		long(g, "buon", 0.18)
		matTo(g)
		miengTron(g, 0.2, 0.22)
		khung(g, 0.9, 0.24, 0.08, 0.14, XANH, { z = 4 })
	end,
	ngacnhien = function(g)
		long(g, "", 0.18)
		matTo(g)
		miengTron(g, 0.13, 0.15)
	end,
	tim = function(g)
		matTim(g)
		maHong(g)
		miengCuoiTo(g, 0.36, 0.28)
	end,
	nhamhiem = function(g)
		long(g, "gian", 0.27)
		mat(g)
		cung(g, 0.57, 0.62, 0.32, 0.14, 6, "duoi")
	end,
}

-- Ảnh mặt vẽ tay đã tải lên Roblox: [biểu cảm] = { ngậm miệng, đang nói }
local ANH: { [string]: { string } } = {
	binhthuong = { "rbxassetid://122212472421026", "rbxassetid://119755095814173" },
	vui = { "rbxassetid://119681638777729", "rbxassetid://71592124702593" },
	cuoi = { "rbxassetid://95425256094193", "rbxassetid://120103622873543" },
	buon = { "rbxassetid://131342888129400", "rbxassetid://105103195814254" },
	khoc = { "rbxassetid://140431802743073", "rbxassetid://78516532880173" },
	tucgian = { "rbxassetid://108788323972539", "rbxassetid://97266480921009" },
	sohai = { "rbxassetid://84792041096522", "rbxassetid://131138076642929" },
	ngacnhien = { "rbxassetid://123004826907889", "rbxassetid://135464671788837" },
	tim = { "rbxassetid://72743650696648", "rbxassetid://128385114509781" },
	nhamhiem = { "rbxassetid://117737491757760", "rbxassetid://140163774931712" },
}
M.ANH = ANH

-- Bộ mặt riêng (ảnh đã tải lên) cho từng nhân vật theo tên model; dùng khi nhân vật chưa có kho biểu cảm anime.
local ANH_RIENG: { [string]: { [string]: { string } } } = {}
M.ANH_RIENG = ANH_RIENG
-- QUAN TRỌNG: MỌI đường dùng ảnh/Decal đã TẢI LÊN Roblox (D_ decal riêng, atlas AnhNgam,
-- bộ ANH/ANH_RIENG) đều bị khống chế bởi công tắc này. Những asset đó hay bị kiểm duyệt /
-- không tải được trên MÁY KHÁCH -> chúng xoá mặt mặc định rồi gán Decal chết -> ĐẦU TRẮNG.
-- Để FALSE: khi không có anime (API tắt / lúc Edit) thì luôn rơi về "mặt vẽ bằng hình khối"
-- (Frame trên SurfaceGui, LUÔN hiện ở cả Edit lẫn Play, không cần API, không tải mạng).
-- => TUYỆT ĐỐI không còn đầu trắng. Chỉ đặt true nếu chắc chắn các asset ảnh còn sống & public.
M.DUNG_ANH = false
M.DUNG_KHO = true -- đặt false để bỏ kho biểu cảm anime riêng, dùng bộ mặt cũ
M.MAT_HINH_KHOI = false -- true: dự phòng cuối là mặt hình khối trên SurfaceGui (nổi khỏi đầu tròn khi nhìn nghiêng)

-- TƯ THẾ MẶT (2026-12-25): mỗi biểu cảm có thêm ảnh nhìn trái / phải / ngước lên / cúi xuống (đủ 4 mức miệng),
-- tự đổi theo góc cổ thật của nhân vật. "trai"/"phai" tính theo NGƯỜI XEM. false = luôn mặt nhìn thẳng.
M.TU_THE = true
-- CHỚP MẮT + NHỊP MIỆNG KIỂU ZOOMY (2026-12-25, đo từng khung video kênh gốc): chớp 0,083 giây, lông mày/nước mắt/miệng
-- giữ nguyên; khi nói cứ 0,1 giây đổi 1 hình miệng, ngắt hơi thì ngậm. false = tắt từng thứ.
M.CHOP_MAT = true
M.NHIP_ZOOMY = true
local DUOI_TU_THE = {
	{ "nhin sang trai", "trai" }, { "nhin trai", "trai" }, { "nhin sang phai", "phai" }, { "nhin phai", "phai" },
	{ "nhin len", "len" }, { "nguoc len", "len" }, { "nhin xuong", "xuong" }, { "cui xuong", "xuong" },
	{ "nhin thang", "thang" },
}

-- tên biểu cảm (không dấu, vd "cuoi toe toet") -> khoá ("cuoitoe")
function M.tim(tenKhongDau: string?): string?
	if not tenKhongDau then
		return nil
	end
	local k = BANG.ten[tenKhongDau]
	if k then
		return k
	end
	-- "cuoi deu nhin trai" / "cuoi deu, nguoc len" -> "cuoideu@trai" (giữ hướng nhìn đó tới lần đổi mặt sau)
	for _, d in DUOI_TU_THE do
		local ten = string.match(tenKhongDau, "^(.-)[%s,]+" .. d[1] .. "$")
		if ten and BANG.ten[ten] then
			return BANG.ten[ten] .. "@" .. d[2]
		end
	end
	return nil
end

-- khoá biểu cảm bất kỳ -> 1 trong 10 biểu cảm gốc (cho bộ mặt cũ, giọng đọc, hiệu ứng, góc máy)
function M.goc(k: string?): string?
	if not k then
		return nil
	end
	k = string.match(k, "^[^@]+") or k
	if MAT[k] then
		return k
	end
	return BANG.goc[k] or k
end

---------------------------------------------------------------- ảnh kho biểu cảm (giải nén khi cần)
-- dữ liệu: base64 của chuỗi lặp [số lần 1-255][r g b a] (tool nén), giải ra RGBA co x co
local daGiai: { [Instance]: any } = setmetatable({}, { __mode = "k" }) :: any
-- KHÔNG dùng bảng khoá yếu (__mode "k") cho trạng thái mặt: lúc Play, Luau có thể thu gom vỏ Lua của
-- Instance dù Decal vẫn còn -> mất "đang dùng bộ mặt nào" giữa câu thoại -> rơi về mặt mặc định Roblox.
-- Giữ khoá mạnh, tự dọn khi Decal/đầu bị xoá (theoDoi).
local dangDung: { [Instance]: { any } } = {}
local demNoi: { [Instance]: number } = {}
-- thông tin để "nói trộn biểu cảm": mỗi Decal nhớ kho + biểu cảm gốc; cache ảnh đã giải theo (kho, biểu cảm)
local tron: { [Instance]: any } = {}
local daTheoDoi: { [Instance]: boolean } = {}
local capThang: { [Instance]: { any } } = {} -- bộ 4 ảnh nhìn thẳng của mặt đang dán
local theHien: { [Instance]: string } = {} -- tư thế đang hiện trên Decal
local daPhucHoi: { [Instance]: boolean } = {} -- Decal đã thử dán lại 1 lần (xem phucHoi)
local function theoDoi(x: Instance)
	if daTheoDoi[x] then
		return
	end
	daTheoDoi[x] = true
	x.Destroying:Connect(function()
		dangDung[x] = nil
		capThang[x] = nil
		theHien[x] = nil
		demNoi[x] = nil
		tron[x] = nil
		daTheoDoi[x] = nil
		daPhucHoi[x] = nil
	end)
end
local capCache: { [Instance]: { [string]: { any } } } = setmetatable({}, { __mode = "k" }) :: any
local poolCache: { [string]: { string } } = {}

local khongDuocPhep = false -- EditableImage bị tắt trong Game Settings > Security: báo 1 lần rồi dùng bộ mặt cũ

local function giaiAnh(sv: StringValue, co: number): any?
	if khongDuocPhep or not RunService:IsRunning() then
		-- lúc Edit: ảnh tạo trong game không hiện và không lưu cùng place -> dùng bộ mặt đã tải lên
		return nil
	end
	local cu = daGiai[sv]
	if cu then
		return cu
	end
	local ok, kq = pcall(function()
		local nen = EncodingService:Base64Decode(buffer.fromstring(sv.Value))
		local n = buffer.len(nen)
		local ra = buffer.create(co * co * 4)
		local vt, cuoi = 0, co * co * 4
		local i = 0
		while i < n and vt < cuoi do
			local lap = buffer.readu8(nen, i)
			local px = buffer.readu32(nen, i + 1)
			if px ~= 0 then
				for _ = 1, lap do
					buffer.writeu32(ra, vt, px)
					vt += 4
				end
			else
				vt += lap * 4 -- buffer mới tạo đã toàn số 0 (trong suốt)
			end
			i += 5
		end
		-- dán bằng Decal phủ cả mặt trước của đầu: chừa lề để mặt nằm đúng chỗ như trước
		-- (ảnh chiếm 85% bề ngang, tâm ở x=0.5, y=0.53)
		local C = math.floor(co / 0.85 + 0.5)
		local x0 = math.floor(C * 0.5 - co / 2 + 0.5)
		local y0 = math.min(math.floor(C * 0.53 - co / 2 + 0.5), C - co)
		local ei = AssetService:CreateEditableImage({ Size = Vector2.new(C, C) })
		ei:WritePixelsBuffer(Vector2.new(x0, y0), Vector2.new(co, co), ra)
		return Content.fromObject(ei)
	end)
	if not ok then
		if string.find(tostring(kq), "not accessible", 1, true) then
			khongDuocPhep = true
			warn("[PHIM] Kho biểu cảm anime cần bật: Home > Game Settings > Security > Allow Mesh / Image APIs. Tạm dùng bộ mặt cũ.")
			return nil
		end
		warn("[PHIM] Không giải được ảnh biểu cảm " .. sv:GetFullName() .. ": " .. tostring(kq))
		return nil
	end
	daGiai[sv] = kq
	return kq
end

-- ẢNH MẶT TRONG THƯ MỤC STUDIO (tool ghi vào content/textures/PhimHuyen/bc/<Bam>/ mỗi lần Nạp):
-- dán bằng Decal -> chiếu đúng lên bề mặt lưới của đầu (đầu tròn, đầu trụ Lego...), mắt mũi miệng
-- dính liền vào đầu ở mọi góc nhìn. Không tải lên Roblox, không cần bật API ảnh, hiện cả Edit lẫn Play.
-- Thiếu file (máy khác / chưa Nạp) -> trả nil -> dùng các cách cũ, không bao giờ đầu trắng.
M.DUNG_THU_MUC = true
local coThuMuc: { [string]: boolean } = {}
-- file có thật trong thư mục Studio? (chỉ gọi lúc Edit; nhớ kết quả trong phiên)
-- -> true / false / nil = CHƯA BIẾT (PreloadAsync không trả lời kịp, vd Edit đang có phiên Play chạy):
-- chưa biết thì người gọi giữ dấu cũ, KHÔNG coi là thiếu file (không tự xoá mặt đang đúng).
local function coFile(tm: string, tep: string?): boolean?
	local khoa = tm .. (tep or "")
	local co = coThuMuc[khoa]
	if co == nil then
		local kq: boolean? = nil
		task.spawn(function()
			local ok = pcall(function()
				ContentProvider:PreloadAsync({ tm .. (tep or "binhthuong_ngam.png") }, function(_, st)
					kq = st == Enum.AssetFetchStatus.Success
				end)
			end)
			if not ok and kq == nil then
				kq = false
			end
		end)
		local t0 = os.clock()
		while kq == nil and os.clock() - t0 < 4 do
			task.wait(0.05)
		end
		co = kq
		if co ~= nil then
			coThuMuc[khoa] = co
		end
	end
	return co
end
-- thư mục này đã có đủ ảnh tư thế chưa? Kiểm tra lúc Edit, ghi dấu lên workspace; lúc Play chỉ đọc dấu.
-- Thiếu ảnh -> luôn dùng mặt nhìn thẳng, không bao giờ dán ảnh không tồn tại (mất mặt).
local function dauTuThe(tm: string): string
	return "PH_TT_" .. (string.match(tm, "/bc/([%w_]+)/$") or "x")
end
local function dauChop(tm: string): string
	return (string.gsub(dauTuThe(tm), "^PH_TT_", "PH_CM_"))
end
local function kiemTuThe(tm: string)
	local cm = coFile(tm, "vui_xuongnham_noi.png")
	if cm ~= nil then
		pcall(function()
			workspace:SetAttribute(dauChop(tm), if cm then true else nil)
		end)
	end
	local co = coFile(tm, "vui_xuong_noi.png")
	if co ~= nil then
		pcall(function()
			workspace:SetAttribute(dauTuThe(tm), if co then true else nil)
		end)
	end
end

-- BỘ MẶT CHUNG (tool luôn ghi vào bc/chung/): dùng cho diễn viên không có kho riêng (nhân vật đã xoá
-- khỏi tool, nhân vật khách tự thêm) hoặc kho cũ không còn ảnh -> mọi đầu đều dán Decal sát mặt,
-- KHÔNG BAO GIỜ rơi về tấm SurfaceGui phẳng (mắt mũi miệng lòi ra khỏi đầu khi nhìn nghiêng).
local TM_CHUNG = "rbxasset://textures/PhimHuyen/bc/chung/"
local function thuMucChung(): string?
	if not M.DUNG_THU_MUC then
		return nil
	end
	if RunService:IsRunning() then
		return if workspace:GetAttribute("PH_MatChung") == TM_CHUNG then TM_CHUNG else nil
	end
	local co = coFile(TM_CHUNG)
	if co == nil then -- chưa biết: giữ dấu cũ
		return if workspace:GetAttribute("PH_MatChung") == TM_CHUNG then TM_CHUNG else nil
	end
	if co then
		kiemTuThe(TM_CHUNG)
	end
	pcall(function()
		workspace:SetAttribute("PH_MatChung", if co then TM_CHUNG else nil)
	end)
	return if co then TM_CHUNG else nil
end
M.thuMucChung = thuMucChung

local function tmBam(kho: Instance, bam: any, dau: string): string?
	if not M.DUNG_THU_MUC or type(bam) ~= "string" then
		return nil
	end
	bam = string.match(bam, "^[^%-]+") or bam
	local tm = "rbxasset://textures/PhimHuyen/bc/" .. bam .. "/"
	-- lúc Nạp (Edit) kiểm tra file có thật và ghi dấu lên kho -> khi Play chỉ đọc dấu
	-- (PreloadAsync trên máy chủ Play có thể treo mãi, nên KHÔNG gọi khi đang chạy).
	-- Lúc Edit LUÔN kiểm tra lại (không tin dấu cũ): Studio tự cập nhật sang thư mục mới chưa có ảnh
	-- -> xoá dấu, rơi về bộ mặt chung thay vì dán Decal trỏ vào file không tồn tại (đầu trắng).
	if RunService:IsRunning() then
		return if kho:GetAttribute(dau) == tm then tm else nil
	end
	local co = coFile(tm)
	if co == nil then -- chưa biết: giữ dấu cũ
		return if kho:GetAttribute(dau) == tm then tm else nil
	end
	if co then
		pcall(function()
			kho:SetAttribute(dau, tm)
		end)
		kiemTuThe(tm)
		return tm
	end
	pcall(function()
		kho:SetAttribute(dau, nil)
	end)
	return nil
end
-- NHÂN VẬT CÓ KÍNH THÁO RỜI: 2 bộ mặt (đeo kính / bỏ kính). BANG.kk: thư mục mặt đeo kính -> thư mục mặt bỏ kính
local function bamCua(kho: Instance): string?
	local bam = kho:GetAttribute("Bam")
	return if type(bam) == "string" then (string.match(bam, "^[^%-]+") or bam) else nil
end
local function dangBoKinh(kho: Instance): boolean
	return kho.Parent ~= nil and kho.Parent:GetAttribute("PH_BoKinh") == true
end
local function thuMucKhongKinh(kho: Instance): string?
	local b = bamCua(kho)
	local kk = b and BANG.kk and BANG.kk[b]
	return if kk then tmBam(kho, kk, "ThuMucAnhKK") else nil
end
local function thuMucAnh(kho: Instance): string?
	if dangBoKinh(kho) or not RunService:IsRunning() then -- lúc Nạp (Edit) kiểm tra sẵn cả bộ bỏ kính
		local t = thuMucKhongKinh(kho)
		if t and dangBoKinh(kho) then
			return t
		end
	end
	return tmBam(kho, kho:GetAttribute("Bam"), "ThuMucAnh")
end

-- "buồn kiểu 2" (khoá buon2), biểu cảm thêm: chỉ thư mục mặt có đúng hình đó mới dùng; nhân vật khác -> hình thường (không mất mặt)
local function khoaBien(k: string, tm: string?): string
	local thuong = BANG.bien and BANG.bien[k]
	if not thuong then
		return k
	end
	local bam = tm and string.match(tm, "/bc/([%w_]+)/$")
	local co = bam and BANG.co_bien and BANG.co_bien[bam]
	return if co and co[k] then k else thuong
end

-- 4 mức mở miệng của 1 biểu cảm trong BỘ MẶT CHUNG (nil nếu máy này chưa có bộ chung)
local function capChung(k: string): { any }?
	local tm = thuMucChung()
	if not tm then
		return nil
	end
	k = khoaBien(k, tm)
	if not (BANG.goc[k] or MAT[k]) then
		k = M.goc(k) or "binhthuong"
		if not (BANG.goc[k] or MAT[k]) then
			k = "binhthuong"
		end
	end
	local function u(muc: string): any
		return Content.fromUri(tm .. k .. "_" .. muc .. ".png")
	end
	return { u("ngam"), u("nho"), u("vua"), u("noi") }
end

-- 4 mức mở miệng (ngậm/nhỏ/vừa/nói) của 1 biểu cảm trong kho; thiếu mức nào thì dùng mức gần nhất
local function capKho(kho: Instance, k: string, co: number): { any }?
	local tm = thuMucAnh(kho)
	k = khoaBien(k, tm)
	if tm and (kho:FindFirstChild(k .. "_ngam") or BANG.goc[k] or MAT[k]) then
		local function u(muc: string): any
			return Content.fromUri(tm .. k .. "_" .. muc .. ".png")
		end
		return { u("ngam"), u("nho"), u("vua"), u("noi") }
	end
	-- kho không có thư mục ảnh (kho cũ / nhân vật đã xoá khỏi tool): dùng bộ mặt chung -> Edit và Play
	-- cùng 1 kiểu mặt (không lúc dựng mặt này, lúc Play lại hiện ảnh nén cũ khác hẳn)
	local cc = capChung(k)
	if cc then
		return cc
	end
	local goc = M.goc(k) or k
	local function lay(ten: string): any?
		local sv = (kho:FindFirstChild(k .. ten) or kho:FindFirstChild(goc .. ten)) :: StringValue?
		return sv and giaiAnh(sv, co)
	end
	local ngam = lay("_ngam")
	if not ngam then
		return nil
	end
	local noi = lay("_noi") or ngam
	return { ngam, lay("_nho") or noi, lay("_vua") or noi, noi }
end

-- như capKho nhưng nhớ lại theo (kho, biểu cảm): lúc nói đổi mặt liên tục mà không giải nén lại
local function capKhoNho(kho: Instance, k: string, co: number): { any }?
	local t = capCache[kho]
	if not t then
		t = {}
		capCache[kho] = t
	end
	local o = if dangBoKinh(kho) then k .. "|kk" else k -- bỏ kính: bộ ảnh khác
	local c = t[o]
	if c == nil then
		c = capKho(kho, k, co)
		if c then
			t[o] = c
		end
	end
	return c
end

-- các biểu cảm CÙNG CẢM XÚC GỐC (goc) với biểu cảm hiện tại -> đổi kiểu mắt khi nói mà KHÔNG lẫn cảm xúc khác.
-- vd "vui" -> vui/mắt sao/nháy mắt/lè lưỡi/thèm (đều vui); "sợ" -> sợ/hoảng/bối rối/choáng. base đứng đầu.
local function poolCua(base: string): { string }
	local p = poolCache[base]
	if p then
		return p
	end
	p = { base }
	local nh = (BANG.goc and BANG.goc[base]) or base
	if BANG.goc then
		for k, g in BANG.goc do
			if g == nh and k ~= base then
				table.insert(p, k)
			end
		end
	end
	poolCache[base] = p
	return p
end

local function khoCua(head: BasePart): Instance?
	local m = head.Parent
	return if m and M.DUNG_KHO then m:FindFirstChild("BieuCam") else nil
end

local function layManHinh(head: BasePart): SurfaceGui
	-- bỏ khuôn mặt vẽ sẵn của đầu Roblox mới (dynamic head)
	if head:IsA("MeshPart") and head.TextureID ~= "" and not head:GetAttribute("GiuTexture") then
		pcall(function()
			head.TextureID = ""
		end)
	end
	local fc = head:FindFirstChildOfClass("FaceControls")
	if fc then
		fc:Destroy()
	end
	local cu = head:FindFirstChild("face")
	if cu and cu:IsA("Decal") then
		cu:Destroy()
	end
	local sg = head:FindFirstChild("Mat") :: SurfaceGui?
	if sg and not sg:IsA("SurfaceGui") then
		sg:Destroy() -- đang là Decal (bộ mặt dán) -> chuyển về giao diện
		sg = nil
	end
	if not sg then
		local moi = Instance.new("SurfaceGui")
		moi.Name = "Mat"
		moi.Face = Enum.NormalId.Front
		moi.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		moi.CanvasSize = Vector2.new(200, 200)
		moi.LightInfluence = 0.3
		moi.Parent = head
		sg = moi
	end
	assert(sg)
	return sg
end

-- mặt cũ còn sót NGOÀI đầu (SurfaceGui/Decal "Mat" của bản tool cũ nằm thẳng trong model, hoặc trỏ
-- Adornee vào đầu) -> 2 mặt chồng lên nhau / mặt phẳng lơ lửng trước đầu. Xoá hết, chỉ giữ 1 mặt trên đầu.
local function donMatThua(head: BasePart)
	local m = head.Parent
	if not m then
		return
	end
	for _, x in m:GetDescendants() do
		if x.Parent ~= head and (x:IsA("SurfaceGui") or x:IsA("Decal")) and x.Name == "Mat" then
			local ad = if x:IsA("SurfaceGui") then x.Adornee else nil
			if x.Parent == m or ad == head then
				pcall(x.Destroy, x)
			end
		end
	end
end

-- Decal bám đúng bề mặt lưới của đầu (đầu bo tròn), nên mắt mũi miệng không bị lòi ra khỏi mặt
-- khi nhìn nghiêng như SurfaceGui (tấm phẳng nằm trên hộp bao của đầu)
local function layDecal(head: BasePart): Decal
	if head:IsA("MeshPart") and head.TextureID ~= "" and not head:GetAttribute("GiuTexture") then
		pcall(function()
			head.TextureID = ""
		end)
	end
	local fc = head:FindFirstChildOfClass("FaceControls")
	if fc then
		fc:Destroy()
	end
	local cu = head:FindFirstChild("face")
	if cu and cu:IsA("Decal") then
		cu:Destroy()
	end
	local d = head:FindFirstChild("Mat")
	if d and not d:IsA("Decal") then
		d:Destroy()
	end
	donMatThua(head)
	local dc = head:FindFirstChild("Mat") :: Decal?
	if not dc then
		local moi = Instance.new("Decal")
		moi.Name = "Mat"
		moi.Face = Enum.NormalId.Front
		moi.Parent = head
		dc = moi
	end
	assert(dc)
	dangDung[dc] = nil
	capThang[dc] = nil
	theHien[dc] = nil
	tron[dc] = nil
	theoDoi(dc)
	theoDoi(head)
	return dc
end

-- ghi luôn đường dẫn ảnh ngậm/nói lên Decal: nếu vì lý do nào mất bảng dangDung thì M.noi vẫn đọc
-- đúng bộ mặt hiện tại (không còn dấu "face.png" cũ từ bản trước làm mặt nhảy về mặt mặc định)
local function ghiDau(dc: Decal, cap: { any })
	local function uri(c: any): string?
		if typeof(c) == "Content" then
			return (c :: any).Uri
		end
		return if type(c) == "string" then c else nil
	end
	dc:SetAttribute("Ngam", uri(cap[1]))
	dc:SetAttribute("Noi", uri(cap[#cap]) or uri(cap[1]))
end

local function anhLabel(sg: SurfaceGui): ImageLabel
	sg:ClearAllChildren()
	local img = Instance.new("ImageLabel")
	img.Name = "Anh"
	img.BackgroundTransparency = 1
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	-- ảnh mặt (atlas) có mắt ở x≈0.29/0.71, y≈0.33; đặt vào giữa mặt trước của đầu khối
	-- (đo bằng lưới trong Studio): mắt x≈0.32/0.68, y≈0.39, miệng y≈0.66 — không tràn ra mép đầu
	img.Position = UDim2.fromScale(0.5, 0.53)
	img.Size = UDim2.fromScale(0.85, 0.85)
	img.ScaleType = Enum.ScaleType.Stretch
	img.Parent = sg
	return img
end

---------------------------------------------------------------- tư thế mặt theo góc cổ
local daTai: { [string]: boolean } = {} -- "thư mục + biểu cảm" đã tải xong ảnh 4 tư thế (chưa xong thì giữ mặt thẳng)
local dangTai: { [string]: boolean } = {}
local dauTheo: { [BasePart]: any } = {} -- the, luc: hướng nhìn; chopToi, chopHet: chớp mắt; muc, mucLuc, noiTu: miệng
local function uriCua(c: any): string
	return if typeof(c) == "Content" then ((c :: any).Uri or "") else tostring(c or "")
end
local function uriThe(u: string, the: string): string
	return (string.gsub(u, "_(%a+)%.png$", "_" .. the .. "_%1.png"))
end
-- tải trước 1 bộ ảnh (4 mức miệng) của 1 tư thế / hình chớp mắt; tải xong mới được dùng
local function taiBo(khoa: string, cap: { any }, ds: { string })
	if daTai[khoa] or dangTai[khoa] then
		return
	end
	dangTai[khoa] = true
	task.spawn(function()
		local anh = {}
		for _, the in ds do
			for _, c in cap do
				table.insert(anh, uriThe(uriCua(c), the))
			end
		end
		local hong = false
		local ok = pcall(function()
			ContentProvider:PreloadAsync(anh, function(_, st)
				if st ~= Enum.AssetFetchStatus.Success then
					hong = true
				end
			end)
		end)
		if ok and not hong then
			daTai[khoa] = true
		end
	end)
end
local function apTuThe(dc: Decal, the: string)
	local thang = capThang[dc]
	if not thang or (theHien[dc] or "thang") == the then
		return
	end
	local moi = thang
	if the ~= "thang" then
		local dau = string.match(uriCua(thang[1]), "^(.*)_%a+%.png$") or ""
		if not daTai[if string.find(the, "nham$") then dau .. "|" .. the else dau] then
			return
		end
		moi = {}
		for i, c in thang do
			moi[i] = Content.fromUri(uriThe(uriCua(c), the))
		end
	end
	-- giữ nguyên mức mở miệng đang hiện
	local hien, muc = uriCua(dc.TextureContent), 1
	for i, c in dangDung[dc] or thang do
		if uriCua(c) == hien then
			muc = i
			break
		end
	end
	dangDung[dc] = moi
	theHien[dc] = the
	dc.TextureContent = moi[muc] or moi[1]
end
-- góc cổ thật (đầu so với thân) -> tư thế; vào/ra lệch ngưỡng để mặt không nhấp nháy khi đầu đung đưa
local function doTuThe(head: BasePart, cu: string): string
	local lenh = head:GetAttribute("TuTheLenh")
	if type(lenh) == "string" then
		return lenh
	end
	local m = head.Parent
	local than = m and (m:FindFirstChild("UpperTorso") or m:FindFirstChild("Torso"))
	if not than or not than:IsA("BasePart") then
		return "thang"
	end
	local v = than.CFrame:VectorToObjectSpace(head.CFrame.LookVector)
	local ngang = math.deg(math.atan2(-v.X, -v.Z)) -- dương: quay về bên trái của nhân vật = bên phải người xem
	local doc = math.deg(math.asin(math.clamp(v.Y, -1, 1)))
	-- máy quay đang ở phía nào của mặt? Đầu đã quay thật rồi mà mặt còn dạt thêm ra xa máy thì mất nửa mặt
	-- -> chỉ đổi tư thế khi hướng nhìn mới còn trong tầm máy thấy đủ mặt
	local mayNgang, mayDoc = 0, 0
	local cam = workspace.CurrentCamera
	if cam then
		local c = head.CFrame:PointToObjectSpace(cam.CFrame.Position)
		if c.Magnitude > 0.01 then
			mayNgang = math.deg(math.atan2(-c.X, -c.Z))
			mayDoc = math.deg(math.asin(math.clamp(c.Y / c.Magnitude, -1, 1)))
		end
	end
	local function qua(gt: number, the: string, vao: number, ra: number, lechMay: number): boolean
		return gt > (if cu == the then ra else vao) and math.abs(lechMay) < (if cu == the then 57 else 52)
	end
	if qua(ngang, "phai", 14, 9, 26 - mayNgang) then
		return "phai"
	elseif qua(-ngang, "trai", 14, 9, -26 - mayNgang) then
		return "trai"
	elseif math.abs(mayNgang) < 60 and qua(doc, "len", 15, 9, 20 - mayDoc) then
		return "len"
	elseif math.abs(mayNgang) < 60 and qua(-doc, "xuong", 14, 9, -20 - mayDoc) then
		return "xuong"
	end
	return "thang"
end
-- chớp mắt: mỗi người 1 nhịp ngẫu nhiên; biểu cảm vốn nhắm mắt thì không có hình chớp
local ngauNhien = Random.new()
local CHOP_DAI = 0.083
local function tenChop(dc: Decal, st: any, nay: number): string
	if not M.CHOP_MAT then
		return st.the
	end
	if not st.chopToi then
		st.chopToi = nay + ngauNhien:NextNumber(0.6, 3)
	end
	local dau = string.match(uriCua(capThang[dc][1]), "^(.*)_%a+%.png$")
	local tm, k = string.match(dau or "", "^(.*/)([^/]+)$")
	if not tm or not (BANG.chop and BANG.chop[k]) or not workspace:GetAttribute(dauChop(tm)) then
		return st.the
	end
	local ten = (if st.the == "thang" then "" else st.the) .. "nham"
	taiBo(dau .. "|" .. ten, capThang[dc], { ten })
	if nay < (st.chopHet or 0) then
		return ten
	end
	if nay >= st.chopToi then
		st.chopHet = nay + CHOP_DAI
		st.chopToi = nay + ngauNhien:NextNumber(2.2, 4.5)
		return if daTai[dau .. "|" .. ten] then ten else st.the
	end
	return st.the
end
-- miệng khi đang nói: vừa -> rộng -> nhỏ -> ngậm, 0,1 giây 1 hình, chạy đều dù giọng to hay nhỏ (như kênh gốc)
local VONG_MIENG = { 3, 4, 2, 1 }
local function mucZoomy(st: any, nay: number): number
	if not st.muc or st.muc <= 1 or nay - st.mucLuc > 5 then
		return 1
	end
	return VONG_MIENG[math.floor((nay - st.noiTu) / 0.1) % 4 + 1]
end
local vongChay = false
local function batTuThe()
	if vongChay or not RunService:IsRunning() then
		return
	end
	vongChay = true
	local dem = 0
	RunService.Heartbeat:Connect(function(dt)
		dem += dt
		local doGoc = dem >= 0.05
		if doGoc then
			dem = 0
		end
		local nay = os.clock()
		for head, st in dauTheo do
			if not head.Parent then
				dauTheo[head] = nil
				continue
			end
			local dc = head:FindFirstChild("Mat")
			if dc and dc:IsA("Decal") and capThang[dc] then
				if doGoc then
					local the = doTuThe(head, st.the)
					if the ~= st.the and nay - st.luc > 0.18 then
						st.the, st.luc = the, nay
					end
				end
				apTuThe(dc, tenChop(dc, st, nay))
				if st.muc and M.NHIP_ZOOMY then
					local m = mucZoomy(st, nay)
					local c = (dangDung[dc] or {})[m]
					if c and uriCua(dc.TextureContent) ~= uriCua(c) then
						dc.TextureContent = c
					end
					if m == 1 and (st.muc <= 1 or nay - st.mucLuc > 5) then
						st.muc = nil -- nói xong: thôi giữ miệng, trả lại cho các lệnh khác
					end
				end
			end
		end
	end)
end
-- gọi ngay sau khi dán mặt mới: nhớ bộ nhìn thẳng, tải trước ảnh tư thế, giữ hướng nhìn đang có
local function ganTuThe(head: BasePart, dc: Decal, cap: { any })
	if not M.TU_THE or #cap < 4 then
		return
	end
	local dau = string.match(uriCua(cap[1]), "^(rbxasset://textures/PhimHuyen/bc/.*)_ngam%.png$")
	local tm = dau and string.match(dau, "^(.*/)[^/]+$")
	if not dau or not tm then
		return
	end
	local coThe = workspace:GetAttribute(dauTuThe(tm)) == true
	-- bộ mặt đeo kính chỉ có hình nhìn thẳng (kính không xoay theo mặt) nhưng vẫn nhép miệng theo nhịp như mọi người
	if not coThe and not (BANG.kk and BANG.kk[string.match(tm, "/bc/([%w_]+)/$") or ""]) then
		return
	end
	capThang[dc] = cap
	theHien[dc] = "thang"
	if not RunService:IsRunning() then
		return
	end
	if coThe then
		taiBo(dau, cap, { "trai", "phai", "len", "xuong" })
	end
	local st = dauTheo[head]
	if not st then
		st = { the = "thang", luc = 0 }
		dauTheo[head] = st
	end
	apTuThe(dc, if type(head:GetAttribute("TuTheLenh")) == "string" then head:GetAttribute("TuTheLenh") :: string else st.the)
	batTuThe()
end

local function datMat(head: BasePart, kieu: string?)
	local k = kieu or "binhthuong"
	local khoa, the = string.match(k, "^([^@]+)@(%a+)$")
	if khoa then
		k = khoa
	end
	head:SetAttribute("TuTheLenh", the)
	local goc = M.goc(k) or "binhthuong"
	if not MAT[goc] then
		goc = "binhthuong"
	end
	-- 1) kho biểu cảm anime riêng của nhân vật
	local kho = khoCua(head)
	-- 1-0) mỗi mặt là 1 ảnh riêng, dán bằng Decal: Decal bám đúng bề mặt lưới của đầu
	-- (SurfaceGui nằm trên mặt phẳng hộp bao, lệch khỏi đầu bo tròn -> mắt miệng như tách khỏi người)
	local cap = M.DUNG_ANH and kho and ((kho:GetAttribute("D_" .. k) or kho:GetAttribute("D_" .. goc)) :: string?)
	if cap then
		local ids = string.split(cap, ",")
		local dc = layDecal(head)
		dc.Texture = ids[1]
		dc:SetAttribute("Ngam", ids[1])
		dc:SetAttribute("Noi", ids[2] or ids[1])
		head:SetAttribute("BieuCam", goc)
		head:SetAttribute("BieuCamRieng", k)
		return
	end
	-- 1a) tấm ghép 32 mặt đã tải lên Roblox: cắt ô bằng ImageRectOffset (hiện cả lúc Edit lẫn Play)
	local anhNgam = M.DUNG_ANH and kho and kho:GetAttribute("AnhNgam")
	if kho and anhNgam then
		local thuTu = string.split((kho:GetAttribute("ThuTu") :: string?) or "", ",")
		local vt = table.find(thuTu, k) or table.find(thuTu, goc)
		if vt then
			local cot = (kho:GetAttribute("Cot") :: number?) or 6
			local o = (kho:GetAttribute("O") :: number?) or 170
			local img = anhLabel(layManHinh(head))
			img.Image = anhNgam
			img.ImageRectSize = Vector2.new(o, o)
			img.ImageRectOffset = Vector2.new(((vt - 1) % cot) * o, math.floor((vt - 1) / cot) * o)
			img:SetAttribute("Ngam", anhNgam)
			img:SetAttribute("Noi", kho:GetAttribute("AnhNoi") or anhNgam)
			head:SetAttribute("BieuCam", goc)
			head:SetAttribute("BieuCamRieng", k)
			return
		end
	end
	if kho then
		local co = (kho:GetAttribute("Co") :: number?) or 320
		local cap = capKhoNho(kho, k, co)
		if cap then
			-- cap = {ngậm, nhỏ, vừa, nói}. Lúc nói, M.noi còn trộn thêm biểu cảm cùng nhóm cho sinh động.
			local dc = layDecal(head)
			dc.TextureContent = cap[1]
			ghiDau(dc, cap)
			dangDung[dc] = cap
			ganTuThe(head, dc, cap)
			daPhucHoi[dc] = nil
			tron[dc] = { kho = kho, co = co, base = k, eb = 0, mo = 0, ebNext = 3, lastMo = false }
			head:SetAttribute("BieuCam", goc)
			head:SetAttribute("BieuCamRieng", k)
			return
		end
	end
	-- 1b) không có kho riêng / kho không còn ảnh -> BỘ MẶT CHUNG, vẫn dán Decal sát đầu
	do
		local capC = capChung(k)
		if capC then
			local dc = layDecal(head)
			dc.TextureContent = capC[1]
			ghiDau(dc, capC)
			dangDung[dc] = capC
			ganTuThe(head, dc, capC)
			daPhucHoi[dc] = nil
			tron[dc] = { kho = nil, co = 0, base = k, eb = 0, mo = 0, ebNext = 3, lastMo = false }
			head:SetAttribute("BieuCam", goc)
			head:SetAttribute("BieuCamRieng", k)
			return
		end
	end
	-- 2) ảnh mặt đã tải lên (bộ chung hoặc bộ riêng theo tên)
	local bo = (head.Parent and ANH_RIENG[head.Parent.Name]) or ANH
	if M.DUNG_ANH and bo[goc] then
		local dc = layDecal(head)
		dc.Texture = bo[goc][1]
		dc:SetAttribute("Ngam", bo[goc][1])
		dc:SetAttribute("Noi", bo[goc][2])
		head:SetAttribute("BieuCam", goc)
		head:SetAttribute("BieuCamRieng", k)
		return
	end
	-- 3) máy chưa có ảnh mặt nào (chưa từng Nạp từ tool): dán mặt mặc định có sẵn trong mọi bản Roblox
	-- bằng Decal -> vẫn dính sát đầu. KHÔNG dùng tấm SurfaceGui ghép hình (nổi lơ lửng trước đầu tròn).
	if not M.MAT_HINH_KHOI then
		local dc = layDecal(head)
		dc.Texture = "rbxasset://textures/face.png"
		dc:SetAttribute("Ngam", dc.Texture)
		dc:SetAttribute("Noi", dc.Texture)
		head:SetAttribute("BieuCam", goc)
		head:SetAttribute("BieuCamRieng", k)
		return
	end
	-- 3b) (tắt mặc định) mặt vẽ bằng hình khối trên SurfaceGui
	local sg = layManHinh(head)
	sg:ClearAllChildren()
	local g = Instance.new("Frame")
	g.Name = "Goc"
	g.BackgroundTransparency = 1
	g.Size = UDim2.fromScale(1, 1)
	g.Parent = sg
	MAT[goc](g)
	local noi = khung(g, 0.5, 0.7, 0.22, 0.17, DEN, { z = 6 })
	noi.Name = "MiengNoi"
	khung(noi, 0.5, 0.75, 0.6, 0.35, LUOI, { z = 7 })
	noi.Visible = false
	head:SetAttribute("BieuCam", goc)
	head:SetAttribute("BieuCamRieng", k)
end

-- HÌNH HIỆN TRÊN MẶT KÍNH (ngôi sao, giọt nước...) theo biểu cảm: Decal dán sát mặt trước của kính (bộ phận Vo_Kinh)
local function hinhKinh(head: BasePart)
	local m = head.Parent
	local v = m and m:FindFirstChild("Vo_Kinh")
	if not (m and v and v:IsA("BasePart")) then
		return
	end
	local kho = khoCua(head)
	local b = kho and bamCua(kho)
	local bang = b and BANG.kinh and BANG.kinh[b]
	local ten = bang and bang[tostring(head:GetAttribute("BieuCamRieng"))]
	local tm = kho and kho:GetAttribute("ThuMucAnh")
	local d = v:FindFirstChild("HinhKinh") :: Decal?
	if not ten or type(tm) ~= "string" or m:GetAttribute("PH_BoKinh") then
		if d then
			d.Transparency = 1
		end
		return
	end
	if not d then
		local moi = Instance.new("Decal")
		moi.Name = "HinhKinh"
		moi.Face = Enum.NormalId.Front
		moi.LocalTransparencyModifier = v.LocalTransparencyModifier -- người đang bị ẩn thì hình cũng ẩn
		moi.Parent = v
		d = moi
	end
	assert(d)
	d.Texture = tm .. "kinh_" .. ten .. ".png"
	d.Transparency = 0
end

function M.dat(head: BasePart, kieu: string?)
	datMat(head, kieu)
	hinhKinh(head)
end

-- đeo / bỏ kính (chỉ nhân vật có kính tháo rời): ẩn hiện kính và đổi sang bộ mặt tương ứng, giữ nguyên biểu cảm đang có.
-- Máy chưa có bộ mặt bỏ kính thì không tháo (tháo ra sẽ thành mặt không có mắt).
function M.kinh(m: Model, deo: boolean): boolean
	local v = m:FindFirstChild("Vo_Kinh")
	local head = m:FindFirstChild("Head")
	if not (v and v:IsA("BasePart") and head and head:IsA("BasePart")) then
		return false
	end
	if deo == (m:GetAttribute("PH_BoKinh") ~= true) then
		return true
	end
	local kho = khoCua(head)
	if not deo and not (kho and thuMucKhongKinh(kho)) then
		return false
	end
	m:SetAttribute("PH_BoKinh", if deo then nil else true)
	v.Transparency = if deo then 0 else 1
	local k = head:GetAttribute("BieuCamRieng")
	local the = head:GetAttribute("TuTheLenh")
	k = if type(k) == "string" and k ~= "" then k else "binhthuong"
	M.dat(head, if type(the) == "string" then k .. "@" .. the else k)
	return true
end

-- Xoay vòng 3 độ mở miệng khi nói (nhỏ=2, vừa=3, rộng=4) cho khớp miệng tự nhiên như kênh lớn,
-- thay vì chỉ đóng/mở. DaoDien gọi M.noi(head, mo) đảo mo liên tục; mỗi lần mo=true chọn 1 độ.
local CHU_KY_NOI = { 4, 3, 2, 4, 3, 4, 2, 3 }

-- cap: {ngậm, nhỏ, vừa, nói}. Trả về ảnh/Content theo mức hiện tại.
local function mucNoi(head: Instance, cap: { any }, mo: boolean): any
	if not mo then
		return cap[1] -- ngậm
	end
	if #cap < 4 then
		return cap[2] or cap[1] -- kho cũ chỉ 2 mức
	end
	local n = (demNoi[head] or 0) + 1
	demNoi[head] = n
	return cap[CHU_KY_NOI[(n % #CHU_KY_NOI) + 1]]
end

-- Nói: MẮT/lông mi VÀ miệng cùng đổi cho sinh động, nhưng CHỈ trong cùng 1 cảm xúc (không lẫn cảm xúc khác):
-- mắt đổi kiểu (các biểu cảm cùng cảm xúc gốc) mỗi 2-3 lần mở miệng, còn miệng đổi hình mỗi nhịp — phối hợp
-- nhịp nhàng theo giọng nói giống/hơn kênh Zoomy. Đặt false để giữ đúng 1 mặt, chỉ nhép miệng.
-- TẮT (false): trộn làm mặt đổi sang biểu cảm khác giữa câu (đang giận lại nhắm mắt cười) -> không khớp
-- cảm xúc giọng đọc. Giữ ĐÚNG biểu cảm ghi ở câu thoại suốt câu, chỉ miệng nhép theo giọng.
M.NOI_TRON = false

-- chọn biểu cảm theo "nhịp mắt" eb (tăng chậm, mỗi 2-3 lần mở miệng): xen kẽ biểu cảm gốc với cùng nhóm
local function bieuCamBeat(base: string, pool: { string }, eb: number): string
	if #pool < 2 then
		return base
	end
	if eb % 2 == 0 then
		return base
	end
	return pool[2 + (math.floor(eb / 2) % (#pool - 1))]
end

-- mặt đang dán mà mất bảng trạng thái (Decal bị thay / script khác dán) -> dán lại đúng biểu cảm câu đang nói
local function phucHoi(head: BasePart, sg: Instance)
	if dangDung[sg] or tron[sg] or daPhucHoi[sg] then
		return
	end
	-- chỉ thử 1 lần cho mỗi Decal (mặt kiểu ảnh tải lên / mặt mặc định không có bảng -> khỏi dán lại mỗi nhịp)
	daPhucHoi[sg] = true
	theoDoi(sg)
	local k = head:GetAttribute("BieuCamRieng")
	if type(k) == "string" and k ~= "" then
		pcall(M.dat, head, k)
	end
end

-- Nhép miệng THEO GIỌNG THẬT: DaoDien đọc chuỗi độ to giọng đọc (tool đo) và đặt thẳng mức miệng
-- muc: 1 ngậm, 2 hé nhỏ, 3 vừa, 4 mở rộng. Biểu cảm (mắt, lông mày) giữ nguyên đúng cảm xúc câu thoại.
function M.nhep(head: BasePart, muc: number)
	head:SetAttribute("NoiLuc", os.clock())
	muc = math.clamp(math.floor(muc), 1, 4)
	local sg = head:FindFirstChild("Mat")
	if sg and sg:IsA("Decal") then
		phucHoi(head, sg)
		local dcNow = head:FindFirstChild("Mat")
		if dcNow and dcNow:IsA("Decal") then
			sg = dcNow
		end
		local cap = dangDung[sg]
		local st = dauTheo[head]
		if cap and M.NHIP_ZOOMY and vongChay and st and capThang[sg] then
			-- vòng Heartbeat (batTuThe) tự đổi hình miệng theo nhịp; ở đây chỉ báo đang có tiếng to cỡ nào
			local nay = os.clock()
			if muc > 1 and (st.muc or 1) <= 1 and (not st.noiTu or nay - (st.tiengLuc or 0) > 0.3) then
				st.noiTu = nay -- bắt đầu cụm từ mới: mở miệng ngay từ hình đầu
			end
			if muc > 1 or (st.muc or 1) > 1 then
				st.tiengLuc = nay
			end
			st.muc, st.mucLuc = muc, nay
			return
		end
		if cap then
			local c = if #cap >= 4 then cap[muc] else (if muc > 1 then (cap[2] or cap[1]) else cap[1])
			sg.TextureContent = c or cap[1]
			return
		end
		sg.Texture = ((if muc > 1 then sg:GetAttribute("Noi") else sg:GetAttribute("Ngam")) :: string?) or sg.Texture
		return
	end
	local anh = sg and sg:FindFirstChild("Anh")
	if anh and anh:IsA("ImageLabel") then
		local cap = dangDung[anh]
		if cap then
			anh.ImageContent = (if #cap >= 4 then cap[muc] else (if muc > 1 then (cap[2] or cap[1]) else cap[1])) or cap[1]
			return
		end
		anh.Image = (if muc > 1 then anh:GetAttribute("Noi") else anh:GetAttribute("Ngam")) or anh.Image
		return
	end
	local g = sg and sg:FindFirstChild("Goc")
	local m = g and g:FindFirstChild("MiengNoi")
	if m and m:IsA("Frame") then
		m.Visible = muc > 1
	end
end

function M.noi(head: BasePart, mo: boolean)
	-- đánh dấu "đang nói" để HanhDong thêm cử chỉ đầu/tay khi thoại (giống kênh gốc)
	head:SetAttribute("NoiLuc", os.clock())
	local sg = head:FindFirstChild("Mat")
	if sg and sg:IsA("Decal") then
		phucHoi(head, sg)
		local dcNow = head:FindFirstChild("Mat")
		if dcNow and dcNow:IsA("Decal") then
			sg = dcNow
		end
		local tr = tron[sg]
		if tr and M.NOI_TRON then
			-- miệng nhép nhanh theo giọng; MẮT/biểu cảm giữ 2-3 lần mở miệng mới đổi (không đổi mỗi nhịp miệng)
			local n = (demNoi[head] or 0) + 1
			demNoi[head] = n
			local pool = tr.pool
			if not pool then
				pool = poolCua(tr.base)
				tr.pool = pool
			end
			-- đếm cạnh lên của "mở miệng" để đổi biểu cảm mắt chậm hơn nhiều so với miệng
			if mo and not tr.lastMo then
				tr.mo += 1
				if tr.mo >= tr.ebNext then
					tr.eb += 1
					tr.ebNext = tr.mo + (if tr.eb % 2 == 0 then 3 else 2) -- giữ mỗi biểu cảm 2-3 lần mở miệng
				end
			end
			tr.lastMo = mo
			local key = bieuCamBeat(tr.base, pool, tr.eb)
			local cap = (if tr.kho then capKhoNho(tr.kho, key, tr.co) else capChung(key)) or dangDung[sg]
			if cap then
				local muc = if mo then CHU_KY_NOI[(n % #CHU_KY_NOI) + 1] else 1
				sg.TextureContent = cap[muc] or cap[1]
			end
			return
		end
		local cap = dangDung[sg]
		if cap then
			sg.TextureContent = mucNoi(head, cap, mo)
			return
		end
		sg.Texture = ((if mo then sg:GetAttribute("Noi") else sg:GetAttribute("Ngam")) :: string?) or sg.Texture
		return
	end
	local anh = sg and sg:FindFirstChild("Anh")
	if anh and anh:IsA("ImageLabel") then
		local cap = dangDung[anh]
		if cap then
			anh.ImageContent = mucNoi(head, cap, mo)
			return
		end
		anh.Image = (if mo then anh:GetAttribute("Noi") else anh:GetAttribute("Ngam")) or anh.Image
		return
	end
	local g = sg and sg:FindFirstChild("Goc")
	local m = g and g:FindFirstChild("MiengNoi")
	if m and m:IsA("Frame") then
		m.Visible = mo
	end
end

return M
