--[[
    [KOReader User Patch] 문서 끝 팝업 간소화 및 진행도 초기화 / 물리 키 매핑 (All Languages)
    [KOReader User Patch] Simplified End-of-Document Dialog, Progress Reset & Hardware Key Mapping (All Languages)

    [KR]
    - 개요: 문서를 끝까지 읽었을 때 나타나는 팝업 창을 간소화하고, 다회독 편의를 위해 진행도 초기화 옵션과 물리 키 조작을 지원합니다.
    - 주요 기능:
      1. 모든 KOReader UI 언어를 지원하며, 순정 팝업 문구와 버튼이 현재 기기 언어에 맞춰 자동 표시됩니다.
      2. 팝업 버튼을 [파일 탐색기]와 [다음 파일 열기] 2개로 단순화합니다.
      3. (옵션) 파일 탐색기나 다음 파일로 이동할 때, 현재 문서의 독서 진행도를 자동으로 1페이지로 되돌립니다.
      4. 폴더의 마지막 파일일 경우, 진행도를 초기화하지 않고 마지막 파일 알림만 간략히 표시합니다.
      5. 기기 볼륨키 및 블루투스 리모컨(방향키, PageUp/Down 등)으로 팝업 옵션을 즉시 실행할 수 있습니다.

    [EN]
    - Overview: Simplifies the dialog shown upon reaching the end of a document, adding an optional progress reset for re-reading and hardware key controls.
    - Key Features:
      1. Supports all KOReader UI languages automatically using KOReader's stock localized dialog text and button labels.
      2. Streamlines the dialog into two buttons: [File browser] and [Open next file].
      3. (Optional) Automatically resets the current document's reading progress back to page 1 when returning to the file browser or opening the next file.
      4. When on the last file in a folder, skips resetting progress and shows a concise notification instead.
      5. Supports device volume keys and Bluetooth remotes (arrow keys, PageUp/Down, etc.) to trigger dialog actions directly.
--]]

-- ============================================================================
-- [사용자 문구 설정 / Text Config]
-- 값을 nil로 두면 KOReader 현재 UI 언어의 순정 문구가 자동으로 표시됩니다.
-- 원하는 문구를 직접 입력하면 해당 문구가 우선 적용됩니다.
-- (Leave values as nil to use KOReader's localized stock text automatically.
--  Enter a custom string to override the corresponding label.)
-- ============================================================================
local TEXT = {
    -- 팝업 상단 제목 (nil 유지 시 순정 원본 전문장 표시)
    -- Dialog header title (keep nil to use the full stock localized message)
    dialog_title     = nil,
    -- 팝업 버튼 문구 / Dialog button labels
    btn_file_manager = nil,
    btn_next_file    = nil,
    -- 폴더의 마지막 파일에서 다음 파일 열기를 시도할 때 표시되는 알림 문구
    -- Toast message shown when trying to open the next file on the last file in a folder
    msg_last_file    = nil,
}

-- ============================================================================
-- [물리 키 설정 / Key Config]
-- 대응시킬 KOReader 키 이름을 자유롭게 추가하거나 삭제할 수 있습니다.
-- "PgBack" / "PgFwd"는 기기별 기본 이전/다음 페이지 물리키 그룹을 자동 포함합니다.
-- 빈 테이블({})로 두면 해당 동작의 물리 키 입력을 비활성화합니다.
-- (Add or remove KOReader key names. "PgBack"/"PgFwd" expand to device page-turn groups.
--  Set to an empty table ({}) to disable hardware key bindings for that action.)
-- ============================================================================
local KEYS = {
    -- 파일 탐색기 이동 (File browser)
    file_manager = { "PgBack", "Left", "Up", "PageUp", "VolumeUp", "RPgBack", "LPgBack" },
    -- 다음 파일 열기 (Open next file)
    next_file    = { "PgFwd", "Right", "Down", "PageDown", "VolumeDown", "RPgFwd", "LPgFwd" },
}

-- ============================================================================
-- [동작 옵션 / Options]
-- true = 켜기 (ON) / false = 끄기 (OFF)
-- ============================================================================
local OPTIONS = {
    -- 파일 탐색기 이동 또는 다음 파일 열기 시 현재 문서 진행도를 1페이지로 초기화
    -- (Reset current document progress to page 1 when leaving or opening next file)
    reset_to_first_page = true,
}
-- ============================================================================

local ButtonDialog = require("ui/widget/buttondialog")
local UIManager = require("ui/uimanager")
local InfoMessage = require("ui/widget/infomessage")
local Device = require("device")
local Input = Device.input
local _ = require("gettext")

local ok_rs, ReaderStatus = pcall(require, "apps/reader/modules/readerstatus")

-- 원본 함수 백업 / Backup original functions
local original_ButtonDialog_new = ButtonDialog.new
local original_InfoMessage_new = InfoMessage.new

-- [상수 및 키 조회 테이블 생성 / Constants & Key Lookup Table Setup]
-- 상단 KEYS 목록(그룹명 포함)을 로드 시점에 1회만 O(1) 해시 테이블로 변환해 런타임 오버헤드를 없앱니다.
-- Convert the KEYS lists (including key groups) into O(1) lookup tables once at load time to avoid runtime overhead.
local function addKeyEntry(set, entry)
    local t = type(entry)
    if t == "string" then
        if set[entry] then return end
        set[entry] = true
        local grp = Input and Input.group and Input.group[entry]
        if grp then
            addKeyEntry(set, grp)
        end
    elseif t == "table" then
        for _, sub in ipairs(entry) do
            addKeyEntry(set, sub)
        end
    end
end

local function buildKeySet(key_list)
    local set = {}
    addKeyEntry(set, key_list)
    return set
end

local KEY_PREV = buildKeySet(KEYS.file_manager)
local KEY_NEXT = buildKeySet(KEYS.next_file)
local EVENT_GOTO_FIRST = OPTIONS.reset_to_first_page and require("ui/event"):new("GotoPage", 1) or nil

-- 내부 상태 플래그 / Internal state flags
local in_end_of_book = false
local pending_next_file = false

local function clearPending()
    pending_next_file = false
end

-- 대기 상태와 잔여 타임아웃 타이머를 함께 해제
-- Clear pending state together with any scheduled fallback timer
local function cancelPending()
    pending_next_file = false
    if UIManager.unschedule then
        UIManager:unschedule(clearPending)
    end
end

-- 마지막 파일 알림 문구에서 첫 번째 문장만 추출
-- Extract only the first sentence from the "last file" notification message
local function shortenToFirstSentence(msg)
    if type(msg) ~= "string" then return msg end
    return msg:match("^(.-%.)%s+") or msg:match("^(.-。)") or msg
end

-- [1. 문서 끝 이벤트 직접 후킹 / 1. Hook End-of-Book Event Directly]
-- 언어와 무관하게 ReaderStatus:onEndOfBook() 호출 시점의 팝업 생성을 식별합니다.
-- Identify dialog creation triggered by ReaderStatus:onEndOfBook() regardless of UI language.
if ok_rs and ReaderStatus and ReaderStatus.onEndOfBook then
    local original_onEndOfBook = ReaderStatus.onEndOfBook
    ReaderStatus.onEndOfBook = function(self, ...)
        in_end_of_book = true
        local ok, res = pcall(original_onEndOfBook, self, ...)
        in_end_of_book = false
        if not ok then error(res) end
        return res
    end
end

-- [2. 마지막 파일 알림창 처리 / 2. Handle "Last File" Notification]
-- 다음 파일이 없어 알림창이 뜰 때 플래그를 해제하여 1페이지 초기화를 방지하고 문구를 간소화합니다.
-- Clear the pending flag to prevent resetting to page 1 when there is no next file, and shorten the message.
InfoMessage.new = function(self, args)
    if pending_next_file and args and args.text == _("This is the last file in the folder. No next file to open.") then
        cancelPending()
        args.text = TEXT.msg_last_file or shortenToFirstSentence(args.text)
    end
    return original_InfoMessage_new(self, args)
end

-- [3. 다음 파일 열기 및 1페이지 초기화 연동 / 3. Hook Next File Opening & Reset to Page 1]
-- reset_to_first_page 옵션이 켜져 있을 때만 활성화되며, 새 파일이 실제로 열리는 시점에 현재 문서를 1페이지로 되돌립니다.
-- Active only when reset_to_first_page is enabled; resets the current document to page 1 right before the new file opens.
if OPTIONS.reset_to_first_page then
    local FileManagerUtil = require("apps/filemanager/filemanagerutil")
    local ReaderUI = require("apps/reader/readerui")
    local original_FMU_openFile = FileManagerUtil.openFile
    local original_ReaderUI_showReader = ReaderUI.showReader

    local function wrapOpenNextFile(original_func)
        if not original_func then return nil end
        return function(a, b, c, d)
            if pending_next_file then
                cancelPending()
                UIManager:broadcastEvent(EVENT_GOTO_FIRST)
                UIManager:scheduleIn(0, function()
                    original_func(a, b, c, d)
                end)
                return
            end
            return original_func(a, b, c, d)
        end
    end

    FileManagerUtil.openFile = wrapOpenNextFile(original_FMU_openFile)
    ReaderUI.showReader = wrapOpenNextFile(original_ReaderUI_showReader)
end

-- [4. 물리 키 및 리모컨 입력 핸들러 / 4. Hardware Key & Remote Input Handler]
local function handleEndDocKeyPress(this, key)
    local k = key and key.key
    if k then
        if KEY_NEXT[k] then
            UIManager:close(this)
            this._trigger_next_file()
            return true
        elseif KEY_PREV[k] then
            UIManager:close(this)
            this._trigger_file_manager()
            return true
        end
    end
    if this._orig_onKeyPress then
        return this._orig_onKeyPress(this, key)
    end
end

-- [5. 문서 끝 팝업 UI 재구성 / 5. Rebuild End-of-Document Dialog UI]
ButtonDialog.new = function(self, args)
    -- args.title이 있을 때만 gettext 비교 수행 (제목 없는 대다수 팝업에서 번역 조회 생략)
    -- Check gettext only when args.title is present (skips translation lookup on untitled dialogs)
    local is_end_of_doc = args and args.buttons and (
        in_end_of_book
        or (args.title and args.title == _("You have reached the end of the document.\nWhat would you like to do?"))
    )

    local triggerFileManager, triggerNextFile

    if is_end_of_doc then
        local label_fm = _("File browser")
        local label_next = _("Open next file")
        local cb_file_manager, cb_next_file

        -- 현재 UI 언어의 gettext 문자열로 '파일 탐색기'와 '다음 파일 열기' 버튼 콜백을 추출합니다.
        -- Extract callbacks for "File browser" and "Open next file" buttons using localized gettext labels.
        for _, row in ipairs(args.buttons) do
            for _, btn in ipairs(row) do
                if not cb_file_manager and btn.text == label_fm then
                    cb_file_manager = btn.callback
                elseif not cb_next_file and btn.text == label_next then
                    cb_next_file = btn.callback
                end
            end
            if cb_file_manager and cb_next_file then break end
        end

        if cb_file_manager and cb_next_file then
            -- 파일 탐색기 이동 동작 / Action: go to file browser
            triggerFileManager = function()
                cancelPending()
                if OPTIONS.reset_to_first_page then
                    UIManager:broadcastEvent(EVENT_GOTO_FIRST)
                    UIManager:scheduleIn(0, cb_file_manager)
                else
                    cb_file_manager()
                end
            end

            -- 다음 파일 열기 동작 / Action: open next file
            triggerNextFile = function()
                cancelPending()
                pending_next_file = true
                cb_next_file()
                if pending_next_file then
                    UIManager:scheduleIn(0.5, clearPending)
                end
            end

            -- 사용자 지정 제목이 있을 때만 덮어씌움 (nil이면 순정 언어별 전문장 그대로 유지)
            -- Override title only if custom dialog_title is provided (keep full localized stock text when nil)
            if TEXT.dialog_title then
                args.title = TEXT.dialog_title
            end

            -- 2버튼 레이아웃 적용 / Apply simplified 2-button layout
            args.buttons = {
                {
                    {
                        text = TEXT.btn_file_manager or label_fm,
                        callback = triggerFileManager,
                    },
                    {
                        text = TEXT.btn_next_file or label_next,
                        callback = triggerNextFile,
                    },
                },
            }
        end
    end

    local dialog = original_ButtonDialog_new(self, args)

    -- 생성된 팝업 객체에 단축키 핸들러를 바인딩합니다.
    -- Bind hardware key handler to the created dialog instance.
    if triggerFileManager and dialog then
        dialog._trigger_file_manager = triggerFileManager
        dialog._trigger_next_file = triggerNextFile
        dialog._orig_onKeyPress = dialog.onKeyPress
        dialog.onKeyPress = handleEndDocKeyPress
    end

    return dialog
end
