-- Structural checks for local raster images before handing them to WezTerm.
-- This module uses plain Lua I/O so the editor and terminal can both load it.
local M = {}
local max_size = 256 * 1024 * 1024
local max_pixels = 256 * 1024 * 1024

local function read(file, count)
  local bytes = file:read(count)
  if bytes and #bytes == count then return bytes end
end

local function integer(bytes, first, count, little_endian)
  local value = 0
  for i = 1, count do
    local offset = little_endian and (first + count - i) or (first + i - 1)
    value = value * 256 + bytes:byte(offset)
  end
  return value
end

local function dimensions(width, height)
  return width > 0 and height > 0 and width * height <= max_pixels
end

local function skip(file, bytes, limit)
  local offset = file:seek()
  return offset and offset + bytes <= limit and file:seek("cur", bytes)
end

-- LuaJIT supplies bit, while standalone Lua 5.3+ has native bit operators.
local has_bit, bit = pcall(require, "bit")
local xor, shift
if has_bit then
  xor, shift = bit.bxor, bit.rshift
elseif bit32 then
  xor, shift = bit32.bxor, bit32.rshift
else
  local native_bit = (loadstring or load)("return function(a,b) return a ~ b end, function(a,b) return a >> b end")
  if native_bit then xor, shift = native_bit() end
end

local crc_table = {}
if xor then
  for i = 0, 255 do
    local value = i
    for _ = 1, 8 do
      local half = shift(value, 1)
      value = value % 2 == 1 and xor(half, 0xedb88320) or half
    end
    crc_table[i] = value
  end
end

local function update_crc(crc, bytes)
  for i = 1, #bytes do
    local index = xor(crc, bytes:byte(i)) % 256
    crc = xor(shift(crc, 8), crc_table[index])
  end
  return crc
end

local function png(file, size)
  if read(file, 8) ~= "\137PNG\r\n\26\n" then return nil, "expected a PNG signature" end
  local first, has_pixels = true, false
  while file:seek() + 12 <= size do
    local header = read(file, 8)
    if not header then return nil, "incomplete PNG chunk header" end
    local length, kind = integer(header, 1, 4), header:sub(5)
    if file:seek() + length + 4 > size then return nil, "truncated PNG chunk" end
    if first and (kind ~= "IHDR" or length ~= 13) then return nil, "missing PNG image header" end
    if not first and kind == "IHDR" then return nil, "duplicate PNG image header" end
    local crc = xor and update_crc(0xffffffff, kind)
    local remaining = length
    while remaining > 0 do
      local bytes = read(file, math.min(remaining, 65536))
      if not bytes then return nil, "truncated PNG chunk" end
      if first then
        local depth, color, compression, filter, interlace = bytes:byte(9, 13)
        local valid_depth = color == 0 and (depth == 1 or depth == 2 or depth == 4 or depth == 8 or depth == 16)
          or color == 3 and (depth == 1 or depth == 2 or depth == 4 or depth == 8)
          or (color == 2 or color == 4 or color == 6) and (depth == 8 or depth == 16)
        if not dimensions(integer(bytes, 1, 4), integer(bytes, 5, 4)) then return nil, "invalid PNG dimensions" end
        if not valid_depth or compression ~= 0 or filter ~= 0 or interlace > 1 then return nil, "invalid PNG image header" end
      end
      if crc then crc = update_crc(crc, bytes) end
      remaining = remaining - #bytes
    end
    local checksum = read(file, 4)
    if not checksum then return nil, "missing PNG checksum" end
    if crc and xor(crc, 0xffffffff) % 4294967296 ~= integer(checksum, 1, 4) then
      return nil, "damaged PNG chunk " .. kind
    end
    if kind == "IDAT" and length > 0 then has_pixels = true end
    if kind == "IEND" then
      if length == 0 and has_pixels and file:seek() == size then return true end
      return nil, "invalid PNG image end"
    end
    first = false
  end
  return nil, "missing PNG end marker"
end

local function jpeg(file, size)
  if read(file, 2) ~= "\255\216" then return nil, "expected a JPEG signature" end
  local has_frame = false
  while file:seek() + 4 <= size do
    if read(file, 1) ~= "\255" then return nil, "invalid JPEG marker" end
    local marker = read(file, 1)
    while marker == "\255" do marker = read(file, 1) end
    if not marker then break end
    marker = marker:byte()
    if marker == 0 or marker == 0xd8 or marker == 0xd9 then break end
    local bytes = read(file, 2)
    if not bytes then break end
    local length = integer(bytes, 1, 2) - 2
    if length < 0 or file:seek() + length > size then return nil, "truncated JPEG segment" end
    if marker == 0xda then
      local scan = length >= 6 and read(file, length)
      local components = scan and scan:byte(1)
      if has_frame and components and components > 0 and length == 4 + 2 * components
        and file:seek() + 2 < size and file:seek("end", -2) then
        if read(file, 2) == "\255\217" then return true end
        return nil, "missing JPEG end marker"
      end
      break
    end
    if marker >= 0xc0 and marker <= 0xcf and marker ~= 0xc4 and marker ~= 0xc8 and marker ~= 0xcc then
      local frame = length >= 6 and read(file, 6)
      if not frame or not dimensions(integer(frame, 4, 2), integer(frame, 2, 2)) then
        return nil, "invalid JPEG dimensions"
      end
      if frame:byte(6) == 0 or length ~= 6 + 3 * frame:byte(6) then return nil, "invalid JPEG frame header" end
      has_frame, length = true, length - #frame
    end
    if not skip(file, length, size) then break end
  end
  return nil, "missing JPEG frame or scan data"
end

local function gif_blocks(file, size)
  local has_data = false
  while true do
    local length = read(file, 1)
    if not length then return nil end
    length = length:byte()
    if length == 0 then return true, has_data end
    if not skip(file, length, size) then return nil end
    has_data = true
  end
end

local function gif_palette(file, flags, size)
  return flags < 128 or skip(file, 3 * 2 ^ (flags % 8 + 1), size)
end

local function gif(file, size)
  local header = read(file, 13)
  if not header or (header:sub(1, 6) ~= "GIF87a" and header:sub(1, 6) ~= "GIF89a") then
    return nil, "expected a GIF signature"
  end
  if not dimensions(integer(header, 7, 2, true), integer(header, 9, 2, true)) then
    return nil, "invalid GIF dimensions"
  end
  if not gif_palette(file, header:byte(11), size) then return nil, "truncated GIF palette" end
  local has_frame = false
  while file:seek() < size do
    local block = read(file, 1)
    if block == ";" then
      if has_frame and file:seek() == size then return true end
      return nil, "invalid GIF image end"
    elseif block == "!" then
      if not read(file, 1) or not gif_blocks(file, size) then return nil, "truncated GIF extension" end
    elseif block == "," then
      local frame = read(file, 9)
      if not frame or not dimensions(integer(frame, 5, 2, true), integer(frame, 7, 2, true)) then
        return nil, "invalid GIF frame dimensions"
      end
      if not gif_palette(file, frame:byte(9), size) then return nil, "truncated GIF frame palette" end
      local code_size = read(file, 1)
      local complete, has_data = gif_blocks(file, size)
      if not code_size or code_size:byte() < 2 or code_size:byte() > 8 or not complete or not has_data then
        return nil, "invalid GIF image data"
      end
      has_frame = true
    else
      return nil, "invalid GIF block"
    end
  end
  return nil, "missing GIF end marker"
end

local function bmp(file, size)
  local header = read(file, 18)
  if not header or header:sub(1, 2) ~= "BM" then return nil, "expected a BMP signature" end
  local declared = integer(header, 3, 4, true)
  local offset = integer(header, 11, 4, true)
  local dib = integer(header, 15, 4, true)
  local limit = declared ~= 0 and declared or size
  if limit > size or offset >= limit or offset < 14 + dib then return nil, "truncated BMP image data" end

  local width, height, planes, bits, compression, length
  if dib == 12 then
    local info = read(file, 8)
    if not info then return nil, "truncated BMP header" end
    width, height = integer(info, 1, 2, true), integer(info, 3, 2, true)
    planes, bits = integer(info, 5, 2, true), integer(info, 7, 2, true)
    compression, length = 0, 0
  elseif dib >= 40 then
    local info = read(file, 20)
    if not info then return nil, "truncated BMP header" end
    width, height = integer(info, 1, 4, true), integer(info, 5, 4, true)
    if height >= 0x80000000 then height = 0x100000000 - height end
    planes, bits = integer(info, 9, 2, true), integer(info, 11, 2, true)
    compression, length = integer(info, 13, 4, true), integer(info, 17, 4, true)
  else
    return nil, "unsupported BMP header"
  end
  if planes ~= 1 or not dimensions(width, height) then return nil, "invalid BMP dimensions" end
  if compression == 0 or compression == 3 or compression == 6 then
    if bits == 0 or bits > 32 then return nil, "invalid BMP bit depth" end
    length = math.floor((width * bits + 31) / 32) * 4 * height
  end
  if offset + length > limit then return nil, "truncated BMP pixels" end
  return true
end

local function webp_frame(file, kind, length)
  if kind == "VP8 " then
    local frame = length > 10 and read(file, 10)
    return frame and frame:byte(1) % 2 == 0 and frame:sub(4, 6) == "\157\1\42"
      and dimensions(integer(frame, 7, 2, true) % 16384, integer(frame, 9, 2, true) % 16384)
  end
  local frame = length > 5 and read(file, 5)
  if not frame or frame:byte(1) ~= 47 then return nil end
  local packed = integer(frame, 2, 4, true)
  local width = packed % 16384 + 1
  local height = math.floor(packed / 16384) % 16384 + 1
  return packed < 0x20000000 and dimensions(width, height)
end

local function webp_chunks(file, limit, animation_frame)
  local has_frame = false
  while file:seek() + 8 <= limit do
    local chunk = read(file, 8)
    if not chunk then return nil, "truncated WebP chunk" end
    local kind, length = chunk:sub(1, 4), integer(chunk, 5, 4, true)
    local end_offset = file:seek() + length
    local next_offset = end_offset + length % 2
    if next_offset > limit then return nil, "truncated WebP chunk" end
    if kind == "VP8 " or kind == "VP8L" then
      if not webp_frame(file, kind, length) then return nil, "invalid WebP frame" end
      has_frame = true
    elseif kind == "VP8X" and not animation_frame then
      local canvas = length == 10 and read(file, 10)
      if not canvas or not dimensions(integer(canvas, 5, 3, true) + 1, integer(canvas, 8, 3, true) + 1) then
        return nil, "invalid WebP canvas"
      end
    elseif kind == "ANMF" and not animation_frame then
      local frame = length >= 24 and read(file, 16)
      if not frame or not dimensions(integer(frame, 7, 3, true) + 1, integer(frame, 10, 3, true) + 1) then
        return nil, "invalid WebP animation frame"
      end
      local valid, reason = webp_chunks(file, end_offset, true)
      if not valid then return nil, reason end
      has_frame = true
    end
    if not file:seek("set", next_offset) then return nil, "truncated WebP chunk" end
  end
  if has_frame and file:seek() == limit then return true end
  return nil, "missing or incomplete WebP image data"
end

local function webp(file, size)
  local header = read(file, 12)
  if not header or header:sub(1, 4) ~= "RIFF" or header:sub(9, 12) ~= "WEBP" then
    return nil, "expected a WebP signature"
  end
  if integer(header, 5, 4, true) + 8 ~= size then return nil, "invalid or truncated WebP container" end
  return webp_chunks(file, size)
end

local checks = { png = png, jpg = jpeg, jpeg = jpeg, gif = gif, bmp = bmp, webp = webp }

function M.validate(path)
  local extension = type(path) == "string" and path:lower():match("%.([^%.\\/]+)$")
  local check = checks[extension]
  if not check then return nil, "unsupported image extension" end
  local file, err = io.open(path, "rb")
  if not file then return nil, err end
  local ok, valid, reason = pcall(function()
    local size = file:seek("end")
    if not size or not file:seek("set", 0) then return nil, "could not read the image file" end
    if size > max_size then return nil, "image exceeds the 256 MiB validation limit" end
    return check(file, size)
  end)
  file:close()
  if not ok then return nil, tostring(valid) end
  return valid, reason
end

return M
