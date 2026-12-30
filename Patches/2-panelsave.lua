--[[
    [KOReader User Patch] 만화 패널 줌(컷 확대) 이미지 잘라 저장 (All Languages)
    [KOReader User Patch] Save Cropped Panel Image from Comic Panel Zoom (All Languages)

    [KR]
    - 개요:
      만화(CBZ/PDF 등) 열람 중 컷을 길게 눌러 실행하는 패널 줌(Panel Zoom) 화면에서
      현재 잘라 보여지는 컷 이미지만 여백·UI 없이 무손실 PNG로 바로 저장합니다.

    - 주요 기능:
      1. 패널 줌 하단 버튼 바에 [저장] 버튼을 자동 추가합니다. (화면 탭 시 표시)
      2. 화면 전체 스크린샷이 아니라 패널 줌이 잘라낸 BlitBuffer(`self.image`)를
         여백·레터박스·UI 없이 그대로 무손실 PNG로 저장합니다.
      3. 옵션(`OPTIONS.png_compression`)으로 내장 LodePNG 기반 무손실 고압축("high"/"max")을
         선택해 파일 용량을 추가로 줄일 수 있습니다.
      4. 기본 모드에서는 패널 줌 실행 시에만 `ImageViewer`/`ButtonTable`을 일시 래핑하고
         저장용 모듈은 실제 저장 시점에 지연 로드해 평상시 오버헤드를 0으로 유지합니다.
      5. KOReader 내장 번역(`gettext`)을 활용하여 모든 UI 언어에 자동 대응합니다.

    [EN]
    - Overview:
      Adds a one-tap Save button to KOReader's Comic Panel Zoom viewer to export
      the currently cropped panel directly as a clean lossless PNG.

    - Key Features:
      1. Automatically injects a [Save] button into the Panel Zoom bottom bar (shown on tap).
      2. Exports the cropped panel BlitBuffer (`self.image`) directly without margins or UI chrome.
      3. Supports optional high-compression lossless PNG presets ("high"/"max") via KOReader's
         built-in LodePNG (`OPTIONS.png_compression`).
      4. Scoped hooking + lazy module loading keeps runtime and boot overhead at zero outside Panel Zoom.
      5. Supports all KOReader UI languages automatically via built-in `gettext` labels.
--]]

-- ============================================================================
-- [사용자 설정 / Configuration]
-- ============================================================================
local OPTIONS = {
    -- 저장 폴더 경로 (nil이면 KOReader 기본 스크린샷 폴더 사용)
    -- Target directory path (nil = use KOReader's configured screenshot directory)
    save_dir = nil,

    -- save_dir 하위에 생성할 하위 폴더명 (예: "panels", nil이면 바로 저장)
    -- Optional subfolder inside save_dir (e.g. "panels", nil = save directly in save_dir)
    subfolder = nil,

    -- 무손실 PNG 압축 프리셋 / Lossless PNG compression preset:
    --   "default" : KOReader 기본 LodePNG 설정 (기본값, 가장 빠름)
    --   "high"    : 32KB LZ77 윈도우 + nicematch 258 + 엔트로피 필터 + auto_convert (무손실 고압축)
    --   "max"     : high + 브루트포스 스캔라인 필터 (최소 용량, 기기에 따라 수 초 소요 가능)
    png_compression = "default",

    -- 저장 완료 후 패널 줌 창을 자동으로 닫을지 여부 (기본값: 켜짐)
    -- Automatically close the Panel Zoom viewer after saving (default: true)
    close_after_save = true,

    -- 패널 줌 진입 시 하단 버튼 바를 즉시 표시할지 여부 (false = 순정과 동일하게 탭 시 표시)
    -- Show bottom button bar immediately when Panel Zoom opens (false = stock tap-to-toggle)
    show_buttons_on_open = false,

    -- true로 설정하면 패널 줌 외 일반 이미지 뷰어(EPUB 삽화 등)에도 [저장] 버튼을 추가합니다.
    -- If true, also adds the [Save] button to regular ImageViewer instances (e.g. EPUB illustrations)
    all_image_viewer = false,
}

local TEXT = {
    -- 버튼 문구 (nil이면 KOReader 현재 UI 언어의 "Save" 자동 사용)
    -- Button label (nil = use KOReader's localized "Save")
    btn_save = nil,
    -- 고압축("high"/"max") 저장 중 표시 문구 (nil이면 현재 UI 언어의 "Save…" 자동 사용)
    -- Indicator shown while encoding in "high"/"max" mode (nil = localized "Save…")
    msg_saving = nil,
}
-- ============================================================================

local ok_rh, ReaderHighlight = pcall(require, "apps/reader/modules/readerhighlight")
if not ok_rh or not ReaderHighlight or not ReaderHighlight.onPanelZoom then
    return
end

local sbyte = string.byte
local sformat = string.format
local sgsub = string.gsub
local smatch = string.match
local ssub = string.sub
local tconcat = table.concat
local tinsert = table.insert
local os_date = os.date
local io_open = io.open
local pcall = pcall
local tostring = tostring

-- 지연 로드 캐시 (실제 패널 줌 / 저장 시점에만 로드)
-- Lazy-loaded module caches (loaded only on first Panel Zoom / Save)
local ButtonTable
local ImageViewer
local Blitbuffer, DataStorage, InfoMessage, Screenshoter, UIManager, ffiutil, lfs, util, _
local ffi, lodepng, lodepng_ready

local function ensureUiModules()
    if not ButtonTable then
        ButtonTable = require("ui/widget/buttontable")
    end
    if not _ then
        _ = require("gettext")
    end
end

local function ensureSaveModules()
    if UIManager then return end
    Blitbuffer = require("ffi/blitbuffer")
    DataStorage = require("datastorage")
    InfoMessage = require("ui/widget/infomessage")
    Screenshoter = require("ui/widget/screenshoter")
    UIManager = require("ui/uimanager")
    ffiutil = require("ffi/util")
    lfs = require("libs/libkoreader-lfs")
    util = require("util")
    if not _ then
        _ = require("gettext")
    end
end

local function ensureLodePng()
    if lodepng_ready ~= nil then
        return lodepng_ready
    end
    local ok = pcall(function()
        ffi = require("ffi")
        require("ffi/lodepng_h")
        pcall(ffi.cdef, "void free(void *ptr);")
        lodepng = ffi.loadlib("lodepng")
    end)
    lodepng_ready = ok and lodepng ~= nil
    return lodepng_ready
end

-- UTF-8 멀티바이트 문자를 깨지 않고 최대 바이트 길이 이하로 안전하게 절단
-- Safely truncate a string to at most max_bytes without splitting a UTF-8 codepoint
local function truncateUtf8(s, max_bytes)
    if #s <= max_bytes then return s end
    local i = max_bytes
    while i > 0 do
        local b = sbyte(s, i + 1)
        if not b or b < 0x80 or b >= 0xC0 then
            break
        end
        i = i - 1
    end
    return ssub(s, 1, i)
end

-- 파일명에 사용할 수 없는 문자 제거 및 길이 정리
-- Sanitize filename component and clamp length
local function sanitizeFilename(name)
    if type(name) ~= "string" or name == "" then return nil end
    name = sgsub(name, "%.[^%.]+$", "")
    name = sgsub(name, '[\\/:*?"<>|%c]+', "_")
    name = sgsub(name, "%s+", " ")
    name = smatch(name, "^%s*(.-)%s*$")
    if not name or name == "" then return nil end
    return truncateUtf8(name, 80)
end

-- 저장 디렉터리 결정 및 생성 / Resolve and ensure target directory exists
local function resolveSaveDir()
    local base_dir = OPTIONS.save_dir
    if not base_dir or base_dir == "" then
        if Screenshoter and Screenshoter.getScreenshotDir then
            base_dir = Screenshoter:getScreenshotDir()
        else
            base_dir = DataStorage:getDataDir() .. "/screenshots"
        end
    end
    base_dir = sgsub(base_dir, "[/\\]+$", "")

    local target_dir = base_dir
    if OPTIONS.subfolder and OPTIONS.subfolder ~= "" then
        local sub = sgsub(OPTIONS.subfolder, "^[/\\]+", "")
        sub = sgsub(sub, "[/\\]+$", "")
        if sub ~= "" then
            target_dir = base_dir .. "/" .. sub
        end
    end

    if not util.makePath(target_dir) then
        return nil
    end
    return target_dir
end

-- 충돌 없는 PNG 출력 경로 생성 / Build collision-safe PNG output path
local function buildOutputPath(dir, doc_file, page)
    local parts = {}
    local book_name = doc_file and sanitizeFilename(ffiutil.basename(doc_file))
    parts[1] = book_name or "Panel"

    if page then
        parts[#parts + 1] = sformat("p%03d", page)
    end
    parts[#parts + 1] = os_date("%Y%m%d_%H%M%S")

    local stem = tconcat(parts, "_")
    local filename = stem .. ".png"
    local fullpath = dir .. "/" .. filename

    local suffix = 2
    while lfs.attributes(fullpath, "mode") ~= nil do
        filename = sformat("%s_%d.png", stem, suffix)
        fullpath = dir .. "/" .. filename
        suffix = suffix + 1
    end

    return fullpath, filename
end

-- LodePNG 고압축 무손실 인코딩 (실패 시 호출 측에서 기본 writePNG로 폴백)
-- High-compression lossless PNG encoding via LodePNG (caller falls back to bb:writePNG on error)
local function writeCompressedPng(bb, filepath, preset)
    if not ensureLodePng() or not bb.getType then
        return false, "lodepng unavailable"
    end

    local bbtype = bb:getType()
    local dump_type, channels, colortype
    if bbtype == Blitbuffer.TYPE_BB4 or bbtype == Blitbuffer.TYPE_BB8 then
        dump_type = Blitbuffer.TYPE_BB8
        channels = 1
        colortype = lodepng.LCT_GREY
    elseif bbtype == Blitbuffer.TYPE_BB8A then
        dump_type = Blitbuffer.TYPE_BB8A
        channels = 2
        colortype = lodepng.LCT_GREY_ALPHA
    elseif bbtype == Blitbuffer.TYPE_BBRGB16 or bbtype == Blitbuffer.TYPE_BBRGB24 then
        dump_type = Blitbuffer.TYPE_BBRGB24
        channels = 3
        colortype = lodepng.LCT_RGB
    elseif bbtype == Blitbuffer.TYPE_BBRGB32 then
        dump_type = Blitbuffer.TYPE_BBRGB32
        channels = 4
        colortype = lodepng.LCT_RGBA
    else
        return false, "unsupported blitbuffer type"
    end

    local w, h = bb:getWidth(), bb:getHeight()
    local bbdump = Blitbuffer.new(w, h, dump_type, nil, w * channels, w)
    if not bbdump then
        return false, "failed to allocate buffer"
    end
    bbdump:blitFrom(bb)

    local state = ffi.new("LodePNGState[1]")
    lodepng.lodepng_state_init(state)
    state[0].info_raw.colortype = colortype
    state[0].info_raw.bitdepth = 8
    -- 흑백 RGB -> Grayscale 또는 저색상 -> Palette 무손실 자동 축소
    -- Losslessly shrink grayscale RGB or low-color panels to smaller PNG color types
    state[0].encoder.auto_convert = 1
    state[0].encoder.zlibsettings.btype = 2
    state[0].encoder.zlibsettings.use_lz77 = 1
    state[0].encoder.zlibsettings.windowsize = 32768
    state[0].encoder.zlibsettings.minmatch = 3
    state[0].encoder.zlibsettings.nicematch = 258
    state[0].encoder.zlibsettings.lazymatching = 1
    state[0].encoder.filter_strategy = preset == "max"
        and lodepng.LFS_BRUTE_FORCE
        or lodepng.LFS_ENTROPY

    local out_ptr = ffi.new("unsigned char*[1]")
    local out_size = ffi.new("size_t[1]")
    local err = lodepng.lodepng_encode(
        out_ptr,
        out_size,
        ffi.cast("const unsigned char*", bbdump.data),
        w,
        h,
        state
    )

    bbdump:free()
    lodepng.lodepng_state_cleanup(state)

    if err ~= 0 then
        if out_ptr[0] ~= nil then
            ffi.C.free(out_ptr[0])
        end
        return false, ffi.string(lodepng.lodepng_error_text(err))
    end

    local fh, open_err = io_open(filepath, "wb")
    if not fh then
        if out_ptr[0] ~= nil then
            ffi.C.free(out_ptr[0])
        end
        return false, open_err or "failed to open output file"
    end

    local write_ok, write_err = fh:write(ffi.string(out_ptr[0], out_size[0]))
    fh:close()
    if out_ptr[0] ~= nil then
        ffi.C.free(out_ptr[0])
    end

    if not write_ok then
        return false, write_err or "failed to write png data"
    end
    return true
end

-- 현재 패널 이미지(BlitBuffer)를 PNG 파일로 저장
-- Export current panel BlitBuffer directly to PNG
local is_saving = false

local function performSave(viewer, bb, filepath, filename, preset, saving_msg)
    local saved, reason = false, nil

    if preset == "high" or preset == "max" then
        local ok, enc_ok = pcall(writeCompressedPng, bb, filepath, preset)
        if ok and enc_ok then
            saved = true
        end
    end

    -- 기본 프리셋이거나 고압축 인코더 폴백 시 KOReader 기본 writePNG 사용
    -- Use stock bb:writePNG for "default" preset or as a safe fallback
    if not saved then
        local ok, write_ok, write_err = pcall(bb.writePNG, bb, filepath)
        saved = ok and (
            write_ok == true
            or (write_ok == nil and not write_err and lfs.attributes(filepath, "mode") == "file")
        )
        if not saved then
            reason = not ok and tostring(write_ok) or tostring(write_err or "unknown error")
        end
    end

    if saving_msg then
        UIManager:close(saving_msg)
    end
    is_saving = false

    if saved then
        UIManager:show(InfoMessage:new{
            text = sformat("%s:\n%s", _("Saved"), filename),
            timeout = 2,
        })
        if OPTIONS.close_after_save and viewer.onClose then
            viewer:onClose()
        end
    else
        UIManager:show(InfoMessage:new{
            text = sformat("%s\n%s", _("Saving failed."), reason or "unknown error"),
            timeout = 3,
        })
    end
end

local function savePanelImage(viewer)
    if is_saving then return end
    ensureSaveModules()

    local bb = viewer.image
    if (not bb or not bb.writePNG) and viewer._image_wg then
        bb = viewer._image_wg._bb or viewer._image_wg.image
    end

    if not bb or not bb.writePNG then
        UIManager:show(InfoMessage:new{
            text = _("Saving failed."),
            timeout = 2,
        })
        return
    end

    local dir = resolveSaveDir()
    if not dir then
        UIManager:show(InfoMessage:new{
            text = _("Saving failed."),
            timeout = 2,
        })
        return
    end

    local filepath, filename = buildOutputPath(dir, viewer._panel_save_file, viewer._panel_save_page)
    local preset = OPTIONS.png_compression
    is_saving = true

    -- 고압축("high"/"max") 프리셋일 때만 저장 중 팝업을 먼저 표시해 E-Ink 불필요 리프레시 방지
    -- Show a "Save…" indicator only for "high"/"max" presets to avoid extra E-Ink flashes on "default"
    if preset == "high" or preset == "max" then
        local saving_msg = InfoMessage:new{
            text = TEXT.msg_saving or sformat("%s…", _("Save")),
            dismissable = false,
        }
        UIManager:show(saving_msg)
        UIManager:forceRePaint()
        UIManager:nextTick(function()
            local ok, err = pcall(performSave, viewer, bb, filepath, filename, preset, saving_msg)
            if not ok then
                UIManager:close(saving_msg)
                is_saving = false
                error(err)
            end
        end)
    else
        local ok, err = pcall(performSave, viewer, bb, filepath, filename, preset, nil)
        if not ok then
            is_saving = false
            error(err)
        end
    end
end

-- [1. ImageViewer.init 중 ButtonTable.new를 일시 래핑하여 저장 버튼 주입]
-- [1. Temporarily wrap ButtonTable.new during ImageViewer.init to inject Save button]
local active_doc_file = nil
local active_page = nil
local in_panel_zoom = false

local function runImageViewerInitWithSave(orig_init, viewer)
    ensureUiModules()

    viewer._panel_save_file = active_doc_file
    viewer._panel_save_page = active_page
    if in_panel_zoom and OPTIONS.show_buttons_on_open then
        viewer.buttons_visible = true
    end

    local prev_bt_new = ButtonTable.new
    local injected = false
    ButtonTable.new = function(bt_self, args)
        if not injected and args and args.show_parent == viewer
            and args.buttons and args.buttons[1] then
            injected = true
            local row = args.buttons[1]
            local insert_pos = #row > 0 and #row or 1
            tinsert(row, insert_pos, {
                id = "panel_save",
                text = TEXT.btn_save or _("Save"),
                callback = function()
                    savePanelImage(viewer)
                end,
            })
        end
        return prev_bt_new(bt_self, args)
    end

    local ok, err = pcall(orig_init, viewer)
    ButtonTable.new = prev_bt_new
    if not ok then error(err) end
end

-- [2. 후킹 등록: all_image_viewer 옵션에 따라 최소 범위만 후킹]
-- [2. Register hooks with minimal scope based on all_image_viewer option]
if OPTIONS.all_image_viewer then
    ImageViewer = require("ui/widget/imageviewer")
    local orig_ImageViewer_init = ImageViewer.init
    ImageViewer.init = function(self)
        return runImageViewerInitWithSave(orig_ImageViewer_init, self)
    end
end

local orig_onPanelZoom = ReaderHighlight.onPanelZoom

ReaderHighlight.onPanelZoom = function(self, arg, ges)
    local doc = self.ui and self.ui.document
    local hold_pos = ges and ges.pos and self.view and self.view.screenToPageTransform
        and self.view:screenToPageTransform(ges.pos)
    active_doc_file = doc and doc.file or nil
    active_page = (hold_pos and hold_pos.page)
        or (self.view and self.view.state and self.view.state.page)
        or (self.ui and self.ui.getCurrentPage and self.ui:getCurrentPage())
    in_panel_zoom = true

    local ok, res
    if OPTIONS.all_image_viewer then
        ok, res = pcall(orig_onPanelZoom, self, arg, ges)
    else
        if not ImageViewer then
            ImageViewer = require("ui/widget/imageviewer")
        end
        local prev_iv_init = ImageViewer.init
        ImageViewer.init = function(iv_self)
            return runImageViewerInitWithSave(prev_iv_init, iv_self)
        end
        ok, res = pcall(orig_onPanelZoom, self, arg, ges)
        ImageViewer.init = prev_iv_init
    end

    in_panel_zoom = false
    active_doc_file = nil
    active_page = nil
    if not ok then error(res) end
    return res
end
