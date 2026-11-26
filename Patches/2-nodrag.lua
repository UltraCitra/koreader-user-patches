--[[
    [KOReader User Patch] 팝업 UI 드래그 이동 비활성화 및 리소스 최적화
    [KOReader User Patch] Disable Popup UI Dragging & Optimize Resources

    [KR]
    - 개요: 사전, 각주, 메뉴 등 각종 팝업 창을 터치할 때 실수로 창이 끌려 이동하는 현상을 방지합니다.
    - 특징:
      1. 전자잉크(E-Ink) 기기에서 손가락 미끄러짐으로 발생하는 불필요한 화면 깜빡임과 잔상을 차단합니다.
      2. 팝업 생성 시 드래그 감지용 제스처 객체(GestureRange, Geom)의 메모리 할당을 생략하여 RAM 점유율을 아낍니다.
      3. KOReader 기본 UI 구조 및 외부 플러그인(Project: Title 등)과 충돌하지 않도록 필수 메타테이블은 보존합니다.

    [EN]
    - Overview: Prevents accidental dragging/moving of popup windows (dictionary, footnotes, menus, etc.) when touching them.
    - Features:
      1. Eliminates unnecessary E-Ink screen flashes and ghosting caused by slight finger slips.
      2. Skips memory allocation of drag-detection gesture objects (GestureRange, Geom) on popup creation to reduce RAM usage.
      3. Preserves essential metatables to avoid conflicts with stock KOReader UI and external plugins (such as Project: Title).
--]]

local MovableContainer = require("ui/widget/container/movablecontainer")

-- 메모리 중복 할당을 막기 위해 정적 빈 함수(No-op) 하나를 재사용합니다.
-- Reuse a single static no-op function to avoid redundant closure allocations.
local noop = function() return false end

-- 1. 초기화(init) 단계에서 드래그 제스처 범위 등록을 생략합니다.
-- 이를 통해 팝업이 열릴 때 불필요한 테이블 생성(RAM 할당)과 터치 시 좌표 대조 연산(CPU 부하)을 원천 차단합니다.
-- 1. Skip registering drag gesture ranges during initialization (init).
-- This prevents unnecessary table allocations (RAM) when popups open and coordinate hit-testing (CPU) on touch.
MovableContainer.init = noop

-- 2. 이동 관련 이벤트 핸들러를 모두 무효화하여 창 위치를 고정합니다.
-- (팝업 내부의 버튼 클릭이나 텍스트 스크롤 등 일반 조작은 정상 작동합니다.)
-- 2. Disable all movement event handlers to lock popup window positions.
-- (Normal interactions inside popups—such as tapping buttons and scrolling text—remain unaffected.)
MovableContainer.onMovableSwipe = noop
MovableContainer.onMovableHold = noop
MovableContainer.onMovableHoldPan = noop
MovableContainer.onMovableHoldRelease = noop
MovableContainer.onMovableTouch = noop
MovableContainer.onMovablePan = noop
MovableContainer.onMovablePanRelease = noop
MovableContainer.onMove = noop
