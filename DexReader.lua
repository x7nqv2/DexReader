--[[
	Dex Reader v2
	Dựa trên Dex++ (Function Dumper / Save File / Explorer)

	Tính năng:
	- Tab: Script | Func | Remote | Module | Nil
	- Decompile source, Đọc Function (chọn từng function), Đọc Tên
	- Lưu File (tên tùy chọn), Lưu Tất Cả (hàng loạt), Copy, Copy Path
	- Tìm trong output, cache GC, lưu cài đặt JSON, nút to + zoom cho mobile
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

-- ========= API executor =========
local getgc_ = getgc or get_gc_objects
local getupvalues_ = (debug and debug.getupvalues) or getupvalues or getupvals
local getconstants_ = (debug and debug.getconstants) or getconstants or getconsts
local getinfo_ = (debug and (debug.getinfo)) or getinfo
local iscclosure_ = iscclosure or is_c_closure or function() return false end
local setclipboard_ = setclipboard or toclipboard
local hasFS = writefile and makefolder and isfolder
local hasDecompile = decompile ~= nil

-- ========= Hằng số & cài đặt =========
local SETTINGS_FILE = "DexReaderSettings.json"
local MAX_DISPLAY = 100000
local MAX_LIST = 500
local DECOMPILE_TIMEOUT = 10
local SCALES = {1, 1.25, 1.5}
local TABS = {
	{"Script", "Script"},
	{"Func", "Func"},
	{"Remote", "Remote"},
	{"Module", "Module"},
	{"Nil", "Nil"},
}

local settings = {
	Folder = "DexReader",
	ScaleIndex = 1,
	Tab = "Script",
	PosXS = 0.5, PosXO = -380, PosYS = 0.5, PosYO = -228,
}

local function loadSettings()
	if isfile and readfile and isfile(SETTINGS_FILE) then
		local ok, data = pcall(function()
			return HttpService:JSONDecode(readfile(SETTINGS_FILE))
		end)
		if ok and type(data) == "table" then
			for k, v in pairs(data) do settings[k] = v end
		end
	end
end

local function saveSettings()
	if writefile then
		pcall(function()
			writefile(SETTINGS_FILE, HttpService:JSONEncode(settings))
		end)
	end
end

loadSettings()

-- ========= Tiện ích =========
local function safeStr(v)
	local ok, s = pcall(tostring, v)
	return ok and s or "<?>"
end

local function safePath(inst)
	local ok, p = pcall(inst.GetFullName, inst)
	return ok and p or safeStr(inst)
end

local function luaPath(inst)
	local parts, cur = {}, inst
	while cur and cur ~= game do
		table.insert(parts, 1, cur)
		cur = cur.Parent
	end
	if cur ~= game then
		return ("-- nil parented: %s [%s]"):format(inst.Name, inst.ClassName)
	end
	local out = ""
	for i, p in ipairs(parts) do
		if i == 1 then
			out = ('game:GetService(%q)'):format(p.ClassName)
		elseif p.Name:match("^[%a_][%w_]*$") then
			out ..= "." .. p.Name
		else
			out ..= ("[%q]"):format(p.Name)
		end
	end
	return out
end

local function sanitize(name)
	return (safeStr(name):gsub("[^%w_%-]", "_")):sub(1, 60)
end

local function describe(v)
	local t = typeof(v)
	if t == "string" then
		local s = v:sub(1, 80):gsub("\n", "\\n")
		return '"' .. s .. '"'
	elseif t == "function" then
		local ok, info = pcall(getinfo_, v)
		local n = ok and info and info.name
		return "function " .. ((n and n ~= "") and n or "?")
	elseif t == "table" then
		return "table (" .. #v .. " phần tử)"
	elseif t == "Instance" then
		return "Instance " .. safePath(v)
	end
	return safeStr(v)
end

local function funcName(f)
	local ok, info = pcall(getinfo_, f)
	if ok and info and info.name and info.name ~= "" then
		return info.name
	end
	return "Unknown"
end

-- ========= GIAO DIỆN (khai báo trước để hàm logic dùng status) =========
local function getParent()
	if gethui then
		local ok, h = pcall(gethui)
		if ok and h then return h end
	end
	local ok = pcall(function() return game:GetService("CoreGui"):GetFullName() end)
	if ok then return game:GetService("CoreGui") end
	return Players.LocalPlayer:WaitForChild("PlayerGui")
end

local gui = Instance.new("ScreenGui")
gui.Name = "DexReaderV2"
gui.ResetOnSpawn = false
gui.Parent = getParent()

local main = Instance.new("Frame")
main.Size = UDim2.fromOffset(760, 456)
main.Position = UDim2.new(settings.PosXS, settings.PosXO, settings.PosYS, settings.PosYO)
main.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
main.BorderSizePixel = 0
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 6)

local uiScale = Instance.new("UIScale")
uiScale.Scale = SCALES[settings.ScaleIndex] or 1
uiScale.Parent = main

local top = Instance.new("TextLabel")
top.Size = UDim2.new(1, 0, 0, 24)
top.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
top.BorderSizePixel = 0
top.Text = "  Dex Reader v2"
top.TextColor3 = Color3.new(1, 1, 1)
top.TextXAlignment = Enum.TextXAlignment.Left
top.Font = Enum.Font.SourceSansBold
top.TextSize = 16
top.Parent = main
Instance.new("UICorner", top).CornerRadius = UDim.new(0, 6)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(28, 24)
closeBtn.Position = UDim2.new(1, -28, 0, 0)
closeBtn.BackgroundTransparency = 1
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.Parent = top
closeBtn.MouseButton1Click:Connect(function()
	saveSettings()
	gui:Destroy()
end)

-- Kéo cửa sổ
do
	local dragging, dragStart, startPos
	top.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, dragStart, startPos = true, i.Position, main.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = (i.Position - dragStart) / uiScale.Scale
			main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			local p = main.Position
			settings.PosXS, settings.PosXO, settings.PosYS, settings.PosYO = p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset
			saveSettings()
		end
	end)
end

local function styleBox(box)
	box.BackgroundColor3 = Color3.fromRGB(38, 38, 38)
	box.TextColor3 = Color3.new(1, 1, 1)
	box.PlaceholderColor3 = Color3.fromRGB(120, 120, 120)
	box.ClearTextOnFocus = false
	box.BorderSizePixel = 0
	box.TextSize = 14
	box.Font = Enum.Font.SourceSans
end

-- Cột trái: tab + tìm + danh sách
local tabButtons = {}
local search = Instance.new("TextBox")
search.Size = UDim2.fromOffset(220, 24)
search.Position = UDim2.fromOffset(6, 58)
search.PlaceholderText = "Tìm theo tên..."
search.Text = ""
styleBox(search)
search.Parent = main

local list = Instance.new("ScrollingFrame")
list.Size = UDim2.fromOffset(220, 340)
list.Position = UDim2.fromOffset(6, 86)
list.BackgroundColor3 = Color3.fromRGB(36, 36, 36)
list.BorderSizePixel = 0
list.ScrollBarThickness = 8
list.CanvasSize = UDim2.new()
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.Parent = main
Instance.new("UIListLayout", list).SortOrder = Enum.SortOrder.LayoutOrder

-- Cột phải: tìm output + output
local outSearch = Instance.new("TextBox")
outSearch.Size = UDim2.fromOffset(522, 24)
outSearch.Position = UDim2.fromOffset(232, 30)
outSearch.PlaceholderText = "Tìm trong output (lọc theo dòng)..."
outSearch.Text = ""
styleBox(outSearch)
outSearch.Parent = main

local output = Instance.new("TextBox")
output.Size = UDim2.fromOffset(522, 296)
output.Position = UDim2.fromOffset(232, 58)
output.BackgroundColor3 = Color3.fromRGB(36, 36, 36)
output.BorderSizePixel = 0
output.TextColor3 = Color3.fromRGB(204, 204, 204)
output.Font = Enum.Font.Code
output.TextSize = 13
output.TextXAlignment = Enum.TextXAlignment.Left
output.TextYAlignment = Enum.TextYAlignment.Top
output.MultiLine = true
output.ClearTextOnFocus = false
output.TextEditable = true -- cho phép bôi đen/copy tay trên mobile
output.Text = "Chọn một mục ở bên trái."
output.Parent = main

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -12, 0, 20)
status.Position = UDim2.new(0, 6, 1, -24)
status.BackgroundTransparency = 1
status.TextColor3 = Color3.fromRGB(170, 170, 170)
status.TextXAlignment = Enum.TextXAlignment.Left
status.Text = "Sẵn sàng"
status.Parent = main

-- ========= Trạng thái =========
local selected -- Instance đang chọn
local fullText = ""
local currentTab = settings.Tab
local funcEntries = {} -- {name, text}
local currentItems = {} -- danh sách đang lọc
local gcIndex, gcBuilding

local function renderOutput()
	local q = outSearch.Text
	local text = fullText
	if q ~= "" then
		local ql, lines = q:lower(), {}
		for line in (fullText .. "\n"):gmatch("(.-)\n") do
			if line:lower():find(ql, 1, true) then
				lines[#lines + 1] = line
			end
		end
		text = #lines > 0 and table.concat(lines, "\n") or "(không có kết quả)"
	end
	if #text > MAX_DISPLAY then
		text = text:sub(1, MAX_DISPLAY) .. "\n... (đã cắt, hãy dùng Lưu File)"
	end
	output.Text = text
end

local function setOutput(text)
	fullText = text
	renderOutput()
end

outSearch:GetPropertyChangedSignal("Text"):Connect(renderOutput)

-- ========= Logic: GC cache =========
local function buildGCIndex(force)
	if not (getgc_ and getinfo_) then return nil end
	if gcBuilding then
		while gcBuilding do task.wait() end
		return gcIndex
	end
	if gcIndex and not force then return gcIndex end

	gcBuilding = true
	local index = {}
	local ok, err = pcall(function()
		local gc = getgc_(true)
		for i, f in ipairs(gc) do
			if type(f) == "function" and not iscclosure_(f) then
				local eok, env = pcall(getfenv, f)
				if eok and type(env) == "table" then
					local s = rawget(env, "script")
					if typeof(s) == "Instance" then
						local t = index[s]
						if not t then t = {} index[s] = t end
						t[#t + 1] = f
					end
				end
			end
			if i % 3000 == 0 then
				status.Text = ("Đang quét GC %d/%d"):format(i, #gc)
				task.wait()
			end
		end
	end)
	gcIndex = index
	gcBuilding = false
	if not ok then status.Text = "Lỗi quét GC: " .. safeStr(err) end
	return gcIndex
end

-- ========= Logic: chức năng =========
local function formatFunction(f, n)
	local out = {}
	local iok, info = pcall(getinfo_, f)
	info = iok and info or {}

	out[#out + 1] = ("[%d] function %s"):format(n, funcName(f))
	out[#out + 1] = ("    dòng: %s | tham số: %s | vararg: %s"):format(
		safeStr(info.linedefined or info.currentline or "?"),
		safeStr(info.numparams or "?"),
		safeStr(info.is_vararg or "?")
	)

	if getupvalues_ then
		local ok, ups = pcall(getupvalues_, f)
		if ok and type(ups) == "table" then
			out[#out + 1] = "    Upvalues:"
			local c = 0
			for i, v in pairs(ups) do
				c += 1
				out[#out + 1] = ("      [%s] %s"):format(safeStr(i), describe(v))
			end
			if c == 0 then out[#out + 1] = "      (trống)" end
		end
	end

	if getconstants_ then
		local ok, consts = pcall(getconstants_, f)
		if ok and type(consts) == "table" then
			out[#out + 1] = "    Constants:"
			local c = 0
			for i, v in pairs(consts) do
				c += 1
				out[#out + 1] = ("      [%s] %s"):format(safeStr(i), describe(v))
			end
			if c == 0 then out[#out + 1] = "      (trống)" end
		end
	end
	return table.concat(out, "\n")
end

local function readFunctions(scr)
	local index = buildGCIndex()
	if not index then
		return "-- Executor không hỗ trợ getgc / getinfo.", {}
	end

	local funcs = index[scr] or {}
	local header = {
		"== ĐỌC FUNCTION ==",
		"-- Script: " .. safePath(scr),
		"",
	}
	local entries, body = {}, {}

	for i, f in ipairs(funcs) do
		local text = formatFunction(f, i)
		local iok, info = pcall(getinfo_, f)
		local line = iok and info and (info.linedefined or info.currentline) or "?"
		entries[#entries + 1] = {
			name = ("%s (dòng %s)"):format(funcName(f), safeStr(line)),
			text = "-- Script: " .. safePath(scr) .. "\n" .. text,
		}
		body[#body + 1] = text
		body[#body + 1] = ("="):rep(60)
	end
	body[#body + 1] = ("Tổng: %d function"):format(#funcs)

	return table.concat(header, "\n") .. table.concat(body, "\n"), entries
end

local function readNames(inst)
	local out = {
		"== ĐỌC TÊN ==",
		"Name      : " .. inst.Name,
		"ClassName : " .. inst.ClassName,
		"Path      : " .. safePath(inst),
		"Lua path  : " .. luaPath(inst),
		"Parent    : " .. (inst.Parent and inst.Parent.Name or "nil"),
		"",
	}
	local children = inst:GetChildren()
	out[#out + 1] = "Children (" .. #children .. "):"
	for _, c in ipairs(children) do
		out[#out + 1] = ("  - %s [%s]"):format(c.Name, c.ClassName)
	end

	if inst:IsA("LuaSourceContainer") then
		local index = buildGCIndex()
		if index then
			out[#out + 1] = ""
			out[#out + 1] = "Tên function trong script:"
			local seen, c = {}, 0
			for _, f in ipairs(index[inst] or {}) do
				local n = funcName(f)
				if not seen[n] then
					seen[n] = true
					c += 1
					out[#out + 1] = "  - " .. n
				end
			end
			if c == 0 then out[#out + 1] = "  (không tìm thấy)" end
		end
	end
	return table.concat(out, "\n")
end

local function decompileSafe(scr)
	if hasDecompile then
		local result, done
		task.spawn(function()
			local ok, r = pcall(decompile, scr)
			result = ok and r or ("-- Lỗi decompile: " .. safeStr(r))
			done = true
		end)
		local t = os.clock()
		while not done and os.clock() - t < DECOMPILE_TIMEOUT do task.wait() end
		if not done then return "-- Decompile timeout (" .. DECOMPILE_TIMEOUT .. "s)" end
		if not result or result == "" then return "-- Decompile trả về rỗng" end
		return result
	elseif getscriptbytecode then
		local ok, bc = pcall(getscriptbytecode, scr)
		if ok and bc then
			return ("-- Executor không có decompile.\n-- Bytecode: %d bytes"):format(#bc)
		end
		return "-- Không lấy được bytecode."
	end
	return "-- Executor không hỗ trợ decompile."
end

local function decompileWithHeader(scr)
	return "-- Path: " .. safePath(scr) .. "\n-- Class: " .. scr.ClassName .. "\n\n" .. decompileSafe(scr)
end

local function ensureFolder()
	if not hasFS then return false end
	local folder = settings.Folder
	if not isfolder(folder) then makefolder(folder) end
	return true
end

local function saveFile(name, text, ext)
	if not hasFS then return false, "Executor không hỗ trợ writefile/makefolder." end
	ensureFolder()
	local path = ("%s/%s.%s"):format(settings.Folder, name, ext or "txt")
	local ok, err = pcall(writefile, path, text)
	if ok then return true, path end
	return false, safeStr(err)
end

-- ========= Danh sách theo tab =========
local function collectItems(tab, q)
	local items = {}
	local function match(name) return q == "" or name:lower():find(q, 1, true) end

	if tab == "Script" then
		for _, inst in ipairs(game:GetDescendants()) do
			if inst:IsA("LuaSourceContainer") and match(inst.Name) then
				items[#items + 1] = {label = (" %s [%s]"):format(inst.Name, inst.ClassName), inst = inst}
			end
		end
	elseif tab == "Remote" then
		for _, inst in ipairs(game:GetDescendants()) do
			if (inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") or inst:IsA("UnreliableRemoteEvent")) and match(inst.Name) then
				items[#items + 1] = {label = (" %s [%s]"):format(inst.Name, inst.ClassName), inst = inst}
			end
		end
	elseif tab == "Module" then
		if getloadedmodules then
			local ok, mods = pcall(getloadedmodules)
			if ok and type(mods) == "table" then
				for _, inst in ipairs(mods) do
					if typeof(inst) == "Instance" and match(inst.Name) then
						items[#items + 1] = {label = (" %s [%s]"):format(inst.Name, inst.ClassName), inst = inst}
					end
				end
			end
		else
			items[1] = {label = " (không có getloadedmodules)"}
		end
	elseif tab == "Nil" then
		if getnilinstances then
			local ok, nils = pcall(getnilinstances)
			if ok and type(nils) == "table" then
				for _, inst in ipairs(nils) do
					if typeof(inst) == "Instance" and match(inst.Name) then
						items[#items + 1] = {label = (" %s [%s]"):format(inst.Name, inst.ClassName), inst = inst}
					end
				end
			end
		else
			items[1] = {label = " (không có getnilinstances)"}
		end
	elseif tab == "Func" then
		for _, e in ipairs(funcEntries) do
			if match(e.name) then
				items[#items + 1] = {label = " " .. e.name, entry = e}
			end
		end
		if #funcEntries == 0 then
			items[1] = {label = " (bấm 'Đọc Function' trước)"}
		end
	end
	return items
end

local function onSelect(item)
	if item.entry then
		setOutput(item.entry.text)
		status.Text = "Function: " .. item.entry.name
		return
	end
	if not item.inst then return end
	selected = item.inst
	status.Text = "Đã chọn: " .. safePath(selected)
	if currentTab == "Remote" then
		setOutput(readNames(selected))
	end
end

local function refreshList()
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("TextButton") then c:Destroy() end
	end
	currentItems = collectItems(currentTab, search.Text:lower())

	for i, item in ipairs(currentItems) do
		if i > MAX_LIST then break end
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, 0, 0, 24)
		b.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
		b.BorderSizePixel = 0
		b.TextColor3 = Color3.new(1, 1, 1)
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.TextTruncate = Enum.TextTruncate.AtEnd
		b.TextSize = 14
		b.Text = item.label
		b.LayoutOrder = i
		b.Parent = list
		b.MouseButton1Click:Connect(function() onSelect(item) end)
	end
	if #currentItems > MAX_LIST then
		status.Text = ("Có %d mục, chỉ hiện %d (dùng ô tìm để lọc)"):format(#currentItems, MAX_LIST)
	end
end

local function setTab(key)
	currentTab = key
	settings.Tab = key
	for k, b in pairs(tabButtons) do
		b.BackgroundColor3 = (k == key) and Color3.fromRGB(11, 90, 175) or Color3.fromRGB(60, 60, 60)
	end
	refreshList()
	saveSettings()
end

for i, t in ipairs(TABS) do
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(42, 24)
	b.Position = UDim2.fromOffset(6 + (i - 1) * 44, 30)
	b.BorderSizePixel = 0
	b.Text = t[1]
	b.TextColor3 = Color3.new(1, 1, 1)
	b.TextSize = 12
	b.Parent = main
	tabButtons[t[2]] = b
	b.MouseButton1Click:Connect(function() setTab(t[2]) end)
end

search.FocusLost:Connect(refreshList)

-- ========= Nút chức năng =========
local function makeBtn(label, x, y, w, cb)
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(w, 28)
	b.Position = UDim2.fromOffset(x, y)
	b.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	b.BorderSizePixel = 0
	b.Text = label
	b.TextSize = 14
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Parent = main
	b.MouseButton1Click:Connect(cb)
	return b
end

local function needSelected()
	if not selected then
		status.Text = "Hãy chọn một mục trước."
		return false
	end
	return true
end

local function needScript()
	if not needSelected() then return false end
	if not selected:IsA("LuaSourceContainer") then
		status.Text = "Mục đang chọn không phải script."
		return false
	end
	return true
end

-- Hàng 1
makeBtn("Decompile", 232, 360, 100, function()
	if not needScript() then return end
	status.Text = "Đang decompile..."
	task.spawn(function()
		setOutput(decompileWithHeader(selected))
		status.Text = "Đã decompile: " .. selected.Name
	end)
end)

makeBtn("Đọc Function", 336, 360, 104, function()
	if not needScript() then return end
	status.Text = "Đang đọc function..."
	task.spawn(function()
		local text, entries = readFunctions(selected)
		funcEntries = entries
		setOutput(text)
		setTab("Func")
		status.Text = ("Đã đọc %d function (bấm từng cái ở bên trái để xem riêng)"):format(#entries)
	end)
end)

makeBtn("Đọc Tên", 444, 360, 80, function()
	if not needSelected() then return end
	task.spawn(function()
		setOutput(readNames(selected))
		status.Text = "Đã đọc tên."
	end)
end)

makeBtn("Copy Path", 528, 360, 90, function()
	if not needSelected() then return end
	if setclipboard_ then
		setclipboard_(luaPath(selected))
		status.Text = "Đã copy path."
	else
		setOutput(luaPath(selected))
		status.Text = "Không có setclipboard, path hiện ở output."
	end
end)

makeBtn("Copy", 622, 360, 132, function()
	if setclipboard_ then
		setclipboard_(fullText)
		status.Text = "Đã copy output."
	else
		status.Text = "Executor không hỗ trợ setclipboard."
	end
end)

-- Hàng 2
local nameBox = Instance.new("TextBox")
nameBox.Size = UDim2.fromOffset(120, 28)
nameBox.Position = UDim2.fromOffset(232, 392)
nameBox.PlaceholderText = "Tên file (tùy chọn)"
nameBox.Text = ""
styleBox(nameBox)
nameBox.Parent = main

local folderBox = Instance.new("TextBox")
folderBox.Size = UDim2.fromOffset(100, 28)
folderBox.Position = UDim2.fromOffset(356, 392)
folderBox.PlaceholderText = "Thư mục"
folderBox.Text = settings.Folder
styleBox(folderBox)
folderBox.Parent = main
folderBox.FocusLost:Connect(function()
	local f = sanitize(folderBox.Text)
	if f == "" then f = "DexReader" end
	settings.Folder = f
	folderBox.Text = f
	saveSettings()
end)

makeBtn("Lưu File", 460, 392, 76, function()
	if fullText == "" then status.Text = "Chưa có nội dung để lưu." return end
	local base = sanitize(nameBox.Text)
	if base == "" then
		base = (selected and sanitize(selected.Name) or "output") .. "_" .. os.time()
	end
	local ext = (fullText:sub(1, 8) == "-- Path:") and "lua" or "txt"
	local ok, res = saveFile(base, fullText, ext)
	status.Text = ok and ("Đã lưu: " .. res) or ("Lỗi: " .. res)
end)

local savingAll = false
makeBtn("Lưu Tất Cả", 540, 392, 88, function()
	if savingAll then status.Text = "Đang lưu hàng loạt, vui lòng chờ..." return end
	if not hasFS then status.Text = "Executor không hỗ trợ writefile." return end

	local targets = {}
	for _, item in ipairs(currentItems) do
		if item.inst and item.inst:IsA("LuaSourceContainer") then
			targets[#targets + 1] = item.inst
		end
	end
	if #targets == 0 then
		status.Text = "Không có script nào trong danh sách (dùng tab Script/Module/Nil)."
		return
	end

	savingAll = true
	task.spawn(function()
		ensureFolder()
		local ok, fail = 0, 0
		for i, scr in ipairs(targets) do
			status.Text = ("Đang lưu %d/%d: %s"):format(i, #targets, scr.Name)
			local src = decompileWithHeader(scr)
			local s = saveFile(("%03d_%s"):format(i, sanitize(scr.Name)), src, "lua")
			if s then ok += 1 else fail += 1 end
			task.wait()
		end
		savingAll = false
		status.Text = ("Xong: %d thành công, %d lỗi -> thư mục %s/"):format(ok, fail, settings.Folder)
	end)
end)

makeBtn("Làm mới GC", 632, 392, 78, function()
	task.spawn(function()
		gcIndex = nil
		buildGCIndex(true)
		status.Text = "Đã làm mới cache GC."
	end)
end)

makeBtn("A+", 714, 392, 40, function()
	settings.ScaleIndex = settings.ScaleIndex % #SCALES + 1
	uiScale.Scale = SCALES[settings.ScaleIndex]
	saveSettings()
	status.Text = "Zoom: x" .. uiScale.Scale
end)

-- Khởi động
setTab(currentTab)
