--[[
    [KOReader User Patch] CBZ ComicInfo.xml 자동 메타데이터 & 북마크 챕터(TOC) 연동
    [KOReader User Patch] Automatic CBZ ComicInfo.xml Metadata & Bookmark-to-TOC Integration

    [KR]
    - 개요:
      CBZ 내부의 ComicInfo.xml을 문서 엔진(PdfDocument) 단계에서 자동으로 읽어옵니다.
      UI/메뉴를 건드리지 않으므로 Project: Title, CoverBrowser 등 모든 파일 탐색기 환경과
      충돌 없이 자동 연동됩니다.

    - 주요 기능:
      1. 메타데이터 자동 추출:
         Title, Series, Number/Volume(연속물 색인), Writer/Penciller, Summary, Genre/Tags, LanguageISO
      2. 북마크 -> 챕터(TOC) 지연 변환:
         Pages 내 Bookmark 속성이 있는 Page 항목을 KOReader 네이티브 목차(TOC)로 변환합니다.
         목차 파싱은 실제 도서를 열람할 때 1회만 수행되며, 완료 후 원본 XML 문자열을 메모리에서 해제합니다.

    [EN]
    - Overview:
      Automatically reads ComicInfo.xml inside CBZ archives at the document engine (PdfDocument) layer.
      Since it does not modify UI/menus, it integrates seamlessly with stock CoverBrowser, Project: Title,
      and other file browser setups without conflicts.

    - Key Features:
      1. Automatic Metadata Extraction:
         Title, Series, Number/Volume (series index), Writer/Penciller, Summary, Genre/Tags, LanguageISO
      2. Lazy Bookmark -> Chapter (TOC) Conversion:
         Converts <Page> entries with a Bookmark attribute inside <Pages> into KOReader native TOC entries.
         TOC parsing runs lazily only once when the book is actually opened, and frees the raw XML string afterward.
--]]

local ok_archiver, Archiver = pcall(require, "ffi/archiver")
if not ok_archiver then
    return
end

local PdfDocument = require("document/pdfdocument")

-- Lua 표준 함수 로컬 캐싱 (전역 테이블 조회 오버헤드 제거)
-- Cache Lua standard functions locally to avoid global table lookup overhead
local sbyte = string.byte
local schar = string.char
local sfind = string.find
local sgmatch = string.gmatch
local sgsub = string.gsub
local slower = string.lower
local smatch = string.match
local ssub = string.sub
local mfloor = math.floor
local tconcat = table.concat
local tsort = table.sort
local tonumber = tonumber
local type = type
local pcall = pcall

-- 메타데이터 파싱 대상 태그 및 닫는 태그 매핑 테이블
-- Target metadata tags mapped to their closing tags
local CLOSING_TAGS = {
    Title = "</Title>",
    Series = "</Series>",
    Number = "</Number>",
    Volume = "</Volume>",
    Writer = "</Writer>",
    Penciller = "</Penciller>",
    Inker = "</Inker>",
    CoverArtist = "</CoverArtist>",
    Summary = "</Summary>",
    LanguageISO = "</LanguageISO>",
    Genre = "</Genre>",
    Tags = "</Tags>",
}

-- 기본 XML 엔티티 치환 테이블
-- Standard XML entity replacement table
local XML_ENTITIES = {
    lt = "<",
    gt = ">",
    quot = '"',
    apos = "'",
    amp = "&",
}

-- <Page> 속성 추출용 사전 정의 패턴 (루프 내 문자열 결합 방지)
-- Predefined patterns for <Page> attribute extraction (avoids string concatenation inside loops)
local PAT_BOOKMARK_DQ = '%sBookmark%s*=%s*"([^"]*)"'
local PAT_BOOKMARK_SQ = "%sBookmark%s*=%s*'([^']*)'"
local PAT_IMAGE_DQ    = '%sImage%s*=%s*"([^"]*)"'
local PAT_IMAGE_SQ    = "%sImage%s*=%s*'([^']*)'"

-- [1. 유틸리티: 문자열 정제 및 XML 엔티티 단일 패스 디코딩]
-- [1. Utilities: String Trimming & Single-Pass XML Entity Decoding]
local function trim(s)
    if not s or s == "" then return nil end
    -- 앞뒤 바이트가 ASCII 공백(<= 32)이 아니면 패턴 매칭 없이 즉시 반환
    -- Fast path: return immediately without pattern matching if boundary bytes are not ASCII whitespace (<= 32)
    if sbyte(s, 1) > 32 and sbyte(s, -1) > 32 then
        return s
    end
    local res = smatch(s, "^%s*(.-)%s*$")
    return res ~= "" and res or nil
end

local function codepointToUtf8(cp)
    if not cp or cp < 0 or cp > 0x10FFFF then return "" end
    if cp < 0x80 then
        return schar(cp)
    elseif cp < 0x800 then
        return schar(
            0xC0 + mfloor(cp / 0x40),
            0x80 + (cp % 0x40)
        )
    elseif cp < 0x10000 then
        return schar(
            0xE0 + mfloor(cp / 0x1000),
            0x80 + (mfloor(cp / 0x40) % 0x40),
            0x80 + (cp % 0x40)
        )
    else
        return schar(
            0xF0 + mfloor(cp / 0x40000),
            0x80 + (mfloor(cp / 0x1000) % 0x40),
            0x80 + (mfloor(cp / 0x40) % 0x40),
            0x80 + (cp % 0x40)
        )
    end
end

local function decodeEntity(ent)
    local mapped = XML_ENTITIES[ent]
    if mapped then return mapped end
    if sbyte(ent, 1) == 35 then -- '#'
        local b2 = sbyte(ent, 2)
        local cp
        if b2 == 120 or b2 == 88 then -- 'x' or 'X'
            cp = tonumber(ssub(ent, 3), 16)
        else
            cp = tonumber(ssub(ent, 2), 10)
        end
        if cp then return codepointToUtf8(cp) end
    end
    return nil
end

local function unescapeXml(s)
    if not s or s == "" then return nil end
    if sfind(s, "<![CDATA[", 1, true) then
        s = sgsub(s, "<!%[CDATA%[(.-)%]%]>", "%1")
    end
    if sfind(s, "&", 1, true) then
        s = sgsub(s, "&([#%w]+);", decodeEntity)
    end
    return trim(s)
end

local function appendUniqueValues(raw, seen, result, count)
    if not raw then return count end
    for item in sgmatch(raw, "[^,;\r\n]+") do
        local cleaned = trim(item)
        if cleaned then
            local key = slower(cleaned)
            if not seen[key] then
                seen[key] = true
                count = count + 1
                result[count] = cleaned
            end
        end
    end
    return count
end

-- 다중 값(작가, 태그 등)을 중복 제거 후 KOReader 표준 구분자(\n)로 결합
-- Deduplicate multi-valued fields (authors, tags, etc.) and join with KOReader's standard separator (\n)
local function joinUniqueValues(a, b)
    if not a then
        if not b then return nil end
        a, b = b, nil
    elseif b and (a == b or slower(a) == slower(b)) then
        b = nil
    end

    -- 단일 값이고 구분자가 없으면 테이블 할당 없이 즉시 반환
    -- Fast path: return directly without table allocation when single value has no delimiters
    if not b and not sfind(a, "[,;\r\n]") then
        return a
    end

    local seen = {}
    local result = {}
    local count = appendUniqueValues(a, seen, result, 0)
    count = appendUniqueValues(b, seen, result, count)
    return count > 0 and tconcat(result, "\n") or nil
end

-- 순수 숫자("01", "1.5") 및 문자가 섞인 표기("1권", "#02", "Vol.3")에서 연속물 색인 추출
-- Extract numeric series index from pure numbers ("01", "1.5") or mixed strings ("1권", "#02", "Vol.3")
local function parseSeriesIndex(raw)
    if not raw then return nil end
    local num = tonumber(raw)
    if num then return num end
    local extracted = smatch(raw, "(%d+%.?%d*)")
    return extracted and tonumber(extracted) or nil
end

-- [2. XML 분리 및 파싱 / 2. XML Splitting & Parsing]
-- 메타데이터 영역과 <Pages> 영역을 분리하고, 북마크가 없는 <Pages> 블록은 폐기
-- Split metadata section from <Pages> block, discarding <Pages> if it contains no Bookmark attributes
local function splitPagesBlock(xml)
    local p_start = sfind(xml, "<Pages", 1, true)
    while p_start do
        local next_b = sbyte(xml, p_start + 6)
        if next_b == 62 or next_b == 32 or next_b == 9 or next_b == 10 or next_b == 13 or next_b == 47 then
            local open_end = sfind(xml, ">", p_start + 6, true)
            if not open_end then
                return xml, nil
            end
            if sbyte(xml, open_end - 1) == 47 then -- <Pages/>
                return ssub(xml, 1, p_start - 1) .. ssub(xml, open_end + 1), nil
            end
            local close_start = sfind(xml, "</Pages>", open_end + 1, true)
            if close_start then
                -- 북마크 속성이 <Pages> 블록 내부에 있을 때만 부분 문자열 할당
                -- Allocate <Pages> substring only when a Bookmark attribute exists inside the block
                local bm = sfind(xml, "Bookmark", open_end + 1, true)
                local pages_xml = (bm and bm <= close_start - 8)
                    and ssub(xml, open_end + 1, close_start - 1)
                    or nil
                local meta_xml = ssub(xml, 1, p_start - 1) .. ssub(xml, close_start + 8)
                return meta_xml, pages_xml
            end
            return xml, nil
        end
        p_start = sfind(xml, "<Pages", p_start + 6, true)
    end
    return xml, nil
end

-- 메타데이터 태그 단일 패스 추출 / Single-pass metadata tag extraction
local function parseMetaXml(meta_xml)
    local raw = {}
    local pos = 1
    local len = #meta_xml

    while pos <= len do
        local lt = sfind(meta_xml, "<", pos, true)
        if not lt then break end
        local gt = sfind(meta_xml, ">", lt + 1, true)
        if not gt then break end

        local b2 = sbyte(meta_xml, lt + 1)
        -- 닫는 태그(</), 주석/선언(<!), 처리지시자(<?), 단일 태그(/>) 제외
        -- Skip closing tags (</), comments/declarations (<!), processing instructions (<?), and self-closing tags (/>)
        if b2 ~= 47 and b2 ~= 33 and b2 ~= 63 and sbyte(meta_xml, gt - 1) ~= 47 then
            local tag = smatch(meta_xml, "^([^%s/>]+)", lt + 1)
            local close_tag = tag and CLOSING_TAGS[tag]
            if close_tag then
                local close_start = sfind(meta_xml, close_tag, gt + 1, true)
                if close_start then
                    raw[tag] = ssub(meta_xml, gt + 1, close_start - 1)
                    pos = close_start + #close_tag
                else
                    pos = gt + 1
                end
            else
                pos = gt + 1
            end
        else
            pos = gt + 1
        end
    end

    local props = {}
    local has_any = false

    local title = unescapeXml(raw.Title)
    if title then props.title = title; has_any = true end

    local series = unescapeXml(raw.Series)
    if series then props.series = series; has_any = true end

    local series_index = parseSeriesIndex(unescapeXml(raw.Number))
        or parseSeriesIndex(unescapeXml(raw.Volume))
    if series_index ~= nil then props.series_index = series_index; has_any = true end

    local authors = joinUniqueValues(unescapeXml(raw.Writer), unescapeXml(raw.Penciller))
        or joinUniqueValues(unescapeXml(raw.Inker), unescapeXml(raw.CoverArtist))
    if authors then props.authors = authors; has_any = true end

    local description = unescapeXml(raw.Summary)
    if description then props.description = description; has_any = true end

    local language = unescapeXml(raw.LanguageISO)
    if language then props.language = language; has_any = true end

    local keywords = joinUniqueValues(unescapeXml(raw.Genre), unescapeXml(raw.Tags))
    if keywords then props.keywords = keywords; has_any = true end

    return has_any and props or nil
end

local function compareTocItems(a, b)
    if a.page ~= b.page then
        return a.page < b.page
    end
    return a._order < b._order
end

-- <Pages> 블록에서 Bookmark 속성이 있는 항목만 추출해 목차(TOC) 배열 생성
-- Extract entries with a Bookmark attribute from <Pages> to build the TOC array
local function parsePagesToc(pages_xml)
    local toc = {}
    local count = 0
    local prev_page = 0
    local need_sort = false

    for attrs in sgmatch(pages_xml, "<Page(%s+.-)/?>") do
        if sfind(attrs, "Bookmark", 1, true) then
            local raw_bm = smatch(attrs, PAT_BOOKMARK_DQ) or smatch(attrs, PAT_BOOKMARK_SQ)
            local bookmark = unescapeXml(raw_bm)
            if bookmark then
                local raw_img = smatch(attrs, PAT_IMAGE_DQ) or smatch(attrs, PAT_IMAGE_SQ)
                local img_idx = tonumber(raw_img)
                if img_idx then
                    local p = mfloor(img_idx) + 1 -- 0-based -> 1-based 변환 / Convert 0-based to 1-based index
                    if p < prev_page then
                        need_sort = true
                    end
                    prev_page = p
                    count = count + 1
                    toc[count] = {
                        page = p,
                        title = bookmark,
                        _order = count,
                    }
                end
            end
        end
    end

    if count == 0 then
        return nil
    end
    if need_sort then
        tsort(toc, compareTocItems)
    end
    return toc
end

-- [3. CBZ 아카이브 판별 및 ComicInfo.xml 추출]
-- [3. CBZ Archive Detection & ComicInfo.xml Extraction]
-- 바이트 비교로 문자열 할당 없이 .cbz 확장자 판별
-- Check .cbz extension via byte comparison without allocating substrings
local function isCbzFile(filepath)
    if type(filepath) ~= "string" then return false end
    local len = #filepath
    if len < 5 then return false end
    local b1, b2, b3, b4 = sbyte(filepath, len - 3, len)
    return b1 == 46                     -- '.'
        and (b2 == 99 or b2 == 67)      -- 'c' / 'C'
        and (b3 == 98 or b3 == 66)      -- 'b' / 'B'
        and (b4 == 122 or b4 == 90)     -- 'z' / 'Z'
end

local function extractComicInfoXml(arc)
    for entry in arc:iterate() do
        local path = entry.path
        if path then
            local len = #path
            if len >= 13 and entry.mode == "file" then
                local last_b = sbyte(path, len)
                -- 끝 바이트('l'/'L'), 파일명 첫 바이트('c'/'C'), 경로 경계('/', '\')를 먼저 바이트 비교해 불필요한 문자열 할당 차단
                -- Pre-filter by trailing 'l'/'L', leading 'c'/'C', and path boundary ('/', '\') to avoid unnecessary string allocations
                if last_b == 108 or last_b == 76 then
                    local first_b = sbyte(path, len - 12)
                    if first_b == 99 or first_b == 67 then
                        local prev_b = len > 13 and sbyte(path, len - 13) or nil
                        if len == 13 or prev_b == 47 or prev_b == 92 then
                            local basename = len == 13 and path or ssub(path, len - 12)
                            if slower(basename) == "comicinfo.xml" then
                                return arc:extractToMemory(path)
                            end
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function readComicInfoXml(filepath)
    local arc = Archiver.Reader:new()
    if not arc:open(filepath) then
        return nil
    end
    local ok, xml_data = pcall(extractComicInfoXml, arc)
    arc:close()
    return ok and xml_data or nil
end

local function ensureComicInfoLoaded(doc)
    if doc._comicinfo_loaded then return end
    doc._comicinfo_loaded = true
    if not isCbzFile(doc.file) then return end

    local xml = readComicInfoXml(doc.file)
    if not xml or xml == "" then return end

    -- UTF-8 BOM 제거 / Strip UTF-8 BOM
    if sbyte(xml, 1) == 239 and sbyte(xml, 2) == 187 and sbyte(xml, 3) == 191 then
        xml = ssub(xml, 4)
    end
    -- 주석이 포함된 경우에만 제거 / Strip XML comments only when present
    if sfind(xml, "<!--", 1, true) then
        xml = sgsub(xml, "<!%-%-.-%-%->", "")
    end

    local meta_xml, pages_xml = splitPagesBlock(xml)
    doc._comicinfo_props = parseMetaXml(meta_xml)
    doc._comicinfo_pages_xml = pages_xml
end

-- [4. PdfDocument 최종 메타데이터(getProps) 후킹 / 4. Hook PdfDocument.getProps]
local orig_getProps = PdfDocument.getProps

PdfDocument.getProps = function(self, ...)
    local props = orig_getProps and orig_getProps(self, ...) or {}
    if not isCbzFile(self.file) then
        return props
    end

    ensureComicInfoLoaded(self)
    local src = self._comicinfo_props
    if src then
        if src.title then props.title = src.title end
        if src.authors then props.authors = src.authors end
        if src.series then props.series = src.series end
        if src.series_index ~= nil then props.series_index = src.series_index end
        if src.description then props.description = src.description end
        if src.keywords then props.keywords = src.keywords end
        if src.language then props.language = src.language end
    end
    return props
end

-- [5. PdfDocument 목차(TOC) 후킹 / 5. Hook PdfDocument.getToc]
local orig_getToc = PdfDocument.getToc

PdfDocument.getToc = function(self)
    if isCbzFile(self.file) then
        ensureComicInfoLoaded(self)
        local toc = self._comicinfo_toc
        if toc == nil and self._comicinfo_pages_xml then
            toc = parsePagesToc(self._comicinfo_pages_xml) or false
            self._comicinfo_toc = toc
            self._comicinfo_pages_xml = nil -- 파싱 완료 후 원본 문자열 메모리 해제 / Free raw XML string after parsing
        end
        if toc then
            local max_page = self.getPageCount and self:getPageCount() or nil
            local result = {}
            for i = 1, #toc do
                local item = toc[i]
                local p = item.page
                if p < 1 then
                    p = 1
                elseif max_page and max_page > 0 and p > max_page then
                    p = max_page
                end
                result[i] = {
                    page = p,
                    depth = 1,
                    title = item.title,
                }
            end
            return result
        end
    end
    return orig_getToc and orig_getToc(self) or {}
end
