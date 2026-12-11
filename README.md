# 삼국지 - 인구와 성곽 시뮬레이션

백성 한 명 한 명이 나이, 가족, 능력치를 가지고 살아가는 삼국지 전략 시뮬레이션입니다.
전체 설계서는 [docs/DESIGN.md](docs/DESIGN.md)에 있습니다.

## 실행 방법 (Windows)
1. [Godot 4](https://godotengine.org/download/windows/) (4.3 이상, 일반 버전)을 내려받아 압축을 풉니다.
2. Godot을 실행하고 [가져오기]를 눌러 이 폴더의 `project.godot`을 선택합니다.
3. 프로젝트가 열리면 오른쪽 위 ▶ 버튼(또는 F5)을 누릅니다.

## 현재 진행 상황
- [x] Phase 1-① 9만 명 개별 인구 생성 + 인구 대시보드
- [ ] Phase 1-② 시간 흐름(1·2·4배속, 스페이스바 일시정지)
- [ ] Phase 1-③ 식량·물자·재화 순환과 직업 배분
- [ ] Phase 1-④ 결혼·출산·노화·사망
- [ ] Phase 1-⑤ 유민 이동

## 시작 설정 바꾸기
- `data/cities.json`: 도시별 인구, 물자, 치안, 직업 비율
- `data/famous_people.json`: 역사 인물(관우·장비 등)의 소속 도시와 능력치
- `scripts/core/game_config.gd`: 나이 보정, 결혼율, 잠재력 분포 등 밸런스 숫자

## 폴더 구성
- `scripts/data/` 인구 저장소, 도시 데이터, JSON 읽기
- `scripts/sim/` 시뮬레이션 규칙 (인구 생성, 능력치 보정, 통계)
- `scripts/view/` 화면
- `tools/` 개발용 점검 도구
