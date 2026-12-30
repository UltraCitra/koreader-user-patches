# KOReader User Patches

[English](./README.md) | **한국어**

**KOReader User Patches**는 전자잉크(E-Ink) 기기에서 KOReader의 사용성을 개선하기 위해 제작한 **Lua 유저 패치 모음**입니다.

> [!NOTE]
> 기기 모델, KOReader 버전, 설치된 플러그인 조합에 따라 예기치 않은 동작이 발생할 수 있으므로 패치 적용 전 기존 설정을 백업해 두시는 것을 권장합니다.

---

## 패치 목록

| 파일명 | 주요 기능 | 비고 |
| --- | --- | --- |
| [`2-nodrag.lua`](#1-2-nodraglua) | 팝업 창 드래그 이동 차단 | 전 버전 호환 |
| [`2-endoc.lua`](#2-2-endoclua) | 문서 끝 팝업 2버튼 간소화, 1페이지 초기화(옵션), 물리 키 매핑 | 전 언어 지원, 리모컨/볼륨키 대응 |
| [`2-comicinfo.lua`](#3-2-comicinfolua) | CBZ 내부 `ComicInfo.xml` 메타데이터 및 북마크 목차(TOC) 자동 연동 | KOReader `v2025.08` 이상 |
| [`2-panelsave.lua`](#4-2-panelsavelua) | 만화 패널 줌에서 잘라낸 컷을 무손실 PNG 이미지로 저장 | 전 언어 지원 |

---

## 주요 패치 상세

### 1. [2-nodrag.lua](./Patches/2-nodrag.lua)
사전, 각주, 메뉴 등 각종 팝업 창을 조작할 때 손가락이 미세하게 밀려 창이 이동하면서 발생하는 **전자잉크 화면 깜빡임과 잔상을 방지**합니다.

- **드래그 이동만 차단**: 팝업 내부의 버튼 터치, 스크롤, 본문 페이지 넘김에는 영향 없이 드래그 이동만 깔끔하게 막아줍니다.
- **플러그인 호환성**: `Project: Title` 등 외부 플러그인 환경에서도 충돌 없이 작동합니다.

### 2. [2-endoc.lua](./Patches/2-endoc.lua)
문서를 마지막 페이지까지 읽었을 때 표시되는 팝업을 간소화하고, 다회독 및 연속 열람 편의를 위해 **진행도 초기화와 물리 키 조작 기능**을 추가합니다.

- **전 언어 자동 대응**: KOReader의 현재 UI 언어를 자동으로 따릅니다.
- **팝업 2버튼 간소화**: 팝업 버튼을 **`파일 탐색기`** 와 **`다음 파일 열기`** 2개로 단순화합니다.
- **1페이지 자동 초기화 (ON/OFF 옵션)**: 파일 탐색기 이동 또는 다음 파일 열기 실행 시 현재 문서의 독서 진행도를 자동으로 **1페이지**로 되돌립니다. (기본값: 켜짐)
- **마지막 파일 예외 처리**: 폴더 내 마지막 파일에서 `다음 파일 열기`를 누르면 진행도를 초기화하지 않고 마지막 파일임을 알리는 간략한 알림만 표시합니다.
- **물리 키 및 리모컨 조작**: 기기 볼륨키 및 블루투스 리모컨(페이지 터너)으로 팝업 옵션을 바로 선택할 수 있습니다.

| 순정 | 패치 적용 |
| --- | --- |
| ![original](./img/endoc_original.png) | ![patched](./img/endoc_patched.png) |

| 동작 | 대응하는 입력 키 |
| --- | --- |
| **파일 탐색기 이동 (+1페이지 초기화)** | 볼륨 상 (`VolumeUp`), 방향키 좌/상 (`Left`, `Up`), `PageUp`, 이전 페이지 키 그룹 (`PgBack`) |
| **다음 파일 열기 (+1페이지 초기화)** | 볼륨 하 (`VolumeDown`), 방향키 우/하 (`Right`, `Down`), `PageDown`, 다음 페이지 키 그룹 (`PgFwd`) |

> [!TIP]
> **커스터마이징 (`TEXT` / `KEYS` / `OPTIONS`)**  
> 코드 최상단의 설정 블록을 수정해 문구, 키 매핑, 동작 옵션을 간단히 변경할 수 있습니다.
> - **`TEXT`**: 팝업 제목(`dialog_title`), 버튼 이름(`btn_file_manager`, `btn_next_file`), 마지막 파일 알림(`msg_last_file`) 문구 지정 (`nil` 유지 시 KOReader UI 언어 자동 적용)
> - **`KEYS`**: 파일 탐색기 이동(`file_manager`) 및 다음 파일 열기(`next_file`)에 대응할 물리 키 이름 목록 편집 (`{}` 지정 시 비활성화)
> - **`OPTIONS.reset_to_first_page`**: `true` 설정 시 1페이지 초기화 활성화 / `false` 설정 시 마지막 페이지 진행도 유지

### 3. [2-comicinfo.lua](./Patches/2-comicinfo.lua)
`.cbz` 파일 내부의 `ComicInfo.xml` 메타데이터와 북마크를 자동으로 불러옵니다.

- **요구 환경**: KOReader `v2025.08` 이상
- **자동 연동 및 속도 유지**: 별도 수동 작업 없이 순정 CoverBrowser 및 `Project: Title`과 자동으로 연동되며, 라이브러리 스캔 속도 저하를 최소화했습니다.
- **지원 항목**: 제목, 시리즈·권호, 저자, 줄거리, 장르/태그, 언어, 북마크(목차)를 지원합니다.

<details>
<summary><strong>지원 메타데이터 상세 매핑</strong></summary>

| `ComicInfo.xml` 태그 | KOReader 필드 | 비고 |
| --- | --- | --- |
| `<Title>` | 제목 (`title`) | 미기재 시 기본 파일명 표시 유지 |
| `<Series>` | 시리즈 (`series`) | 연속물 묶기 및 배지 연동 |
| `<Number>` (보조: `<Volume>`) | 연속물 색인 (`series_index`) | `"01"`, `"1.5"`, `"1권"`, `"#02"` 등 숫자 자동 추출 |
| `<Writer>`, `<Penciller>` | 저자 (`authors`) | 중복 제거 후 결합 (미기재 시 `Inker`/`CoverArtist` 보조) |
| `<Summary>` | 설명 (`description`) | 책 정보 줄거리 표시 |
| `<Genre>`, `<Tags>` | 키워드 (`keywords`) | 중복 제거 후 결합 |
| `<LanguageISO>` | 언어 (`language`) | `ko`, `ja`, `en` 등 |

</details>

> [!IMPORTANT]
> **적용 후 주의사항 (캐시 갱신)**  
> 패치 적용 전에 이미 열어본 폴더의 CBZ 파일은 기존 캐시 DB에 메타데이터가 빈 상태로 저장되어 있을 수 있습니다.  
> 패치 적용 후 파일 탐색기 설정에서 **캐시된 책 정보 새로 고침**을 실행해 주세요. (이후 새로 추가되는 CBZ 파일부터는 자동으로 인식됩니다.)

### 4. [2-panelsave.lua](./Patches/2-panelsave.lua)
만화 열람 중 컷을 길게 눌러 실행하는 **패널 줌(Panel Zoom)** 하단 바에 **`저장`** 버튼을 추가해, 현재 잘라 보여지는 컷만 여백 없이 무손실 PNG 이미지로 저장합니다.

> [!TIP]
> **커스터마이징 (`OPTIONS` / `TEXT`)**  
> 코드 최상단의 설정 블록에서 저장 동작을 간편하게 변경할 수 있습니다.
> - **`OPTIONS.save_dir` / `subfolder`**: 저장 경로 또는 하위 폴더 지정 (`nil` 유지 시 KOReader 기본 스크린샷 폴더 사용)
> - **`OPTIONS.png_compression`**: `"default"`(기본값, 가장 빠름), `"high"`(무손실 고압축), `"max"`(최소 용량, 다소 느림)
> - **`OPTIONS.close_after_save` / `show_buttons_on_open` / `all_image_viewer`**: 저장 후 자동 닫기(기본값: 켜짐), 진입 시 버튼 바로 표시, 일반 이미지 뷰어(EPUB 삽화 등) 확장 적용 여부 설정
> - **`TEXT.btn_save` / `msg_saving`**: 저장 버튼 및 저장 중 알림 문구 지정 (`nil` 유지 시 KOReader UI 언어 자동 적용)

---

## 설치 및 사용 방법

1. 원하는 패치 파일(`.lua`)을 `Patches/` 폴더에서 내려받습니다.
2. 기기의 KOReader 설정 디렉터리 하위 `patches/` 폴더에 복사한 뒤 KOReader를 재시작합니다.

```text
<KOReader 디렉터리>/patches/
├── 2-nodrag.lua
├── 2-endoc.lua
├── 2-comicinfo.lua
└── 2-panelsave.lua
```

- 기기별 `patches/` 폴더 위치 및 자세한 적용 방법은 [KOReader 공식 문서 (User Patches)](https://koreader.rocks/user_guide/#L2-userpatches)를 참고하세요.

---

## 테스트 환경

Onyx Boox Go 7 컬러 GEN II (Android 13) · KOReader `v2026.07.1` · Project: Title `v3.8.3` · 8BitDo Micro (Keyboard 모드)

---

## 라이선스

이 프로젝트는 **MIT License** 하에 배포됩니다. 자세한 내용은 [LICENSE](./LICENSE)를 참고하세요.  
이 프로젝트는 생성형 AI와의 협업을 통해 설계·구현·문서화되었습니다.
