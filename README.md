# UART RX + ASCII Decoder — UVM Verification

![Language](https://img.shields.io/badge/SystemVerilog-UVM-1f425f)
![Simulator](https://img.shields.io/badge/Simulator-Synopsys%20VCS%20%2F%20Verdi-555)
![Scoreboard](https://img.shields.io/badge/Scoreboard-361%2F361%20PASS-brightgreen)
![Coverage](https://img.shields.io/badge/Functional%20Coverage-100%25-brightgreen)
![SVA](https://img.shields.io/badge/SVA-5%20properties%20%C2%B7%200%20error-brightgreen)

PC 명령 문자(`R` / `C` / `U`)를 UART로 받아 스톱워치 제어 신호로 바꾸는 **UART RX + ASCII Decoder**를 하나의 DUT로 묶고, **UVM 테스트벤치**로 검증한 프로젝트입니다.
리셋, 256개 전체 문자, baud 오차와 프레임 간격의 랜덤 조합까지 시나리오를 나눠 검증했습니다. Scoreboard, Assertion(SVA), Functional Coverage로 결과를 수치화했습니다.

| Scoreboard | UVM_ERROR / FATAL | Functional Coverage | Assertion | Simulation Time |
|:---:|:---:|:---:|:---:|:---:|
| **361 / 361 PASS** | **0 / 0** | **100 %** | **5개 위반 0** | 378.3 ms |

- **기간**: 2026.11 (발표 2026.11.30)
- **도구**: SystemVerilog / UVM, Synopsys VCS, Verdi
- **연관 프로젝트**: [Stopwatch](https://github.com/PARK-min-ki/Verilog_personal_project_stopwatch) · [UART_FIFO_LoopBack](https://github.com/PARK-min-ki/Verilog_personal_project_uart_fifo_loopback) 
---

## Table of Contents
1. [DUT 개요](#1-dut-개요)
2. [검증 계획](#2-검증-계획)
3. [Testbench 구조](#3-testbench-구조)
4. [Scoreboard · SVA · Coverage](#4-scoreboard--sva--coverage)
5. [검증 결과](#5-검증-결과)
6. [Troubleshooting](#6-troubleshooting)
7. [파일 구조](#7-파일-구조)
8. [실행 방법](#8-실행-방법)
9. [결론 및 향후 과제](#9-결론-및-향후-과제)

---

## 1. DUT 개요

![dut](docs/images/dut.png)

`uart_top` = `baud_tick_gen` → `uart_rx` → `ascii_decoder`

| 항목 | 스펙 |
|---|---|
| 통신 규격 | 9600 bps, 8N1 (parity 없음), LSB first |
| 샘플링 | ×16 오버샘플링 (651 clk마다 `b_tick`), bit 중앙 샘플 |
| 수신 완료 | `rx_done` 1 clk 펄스 + `rx_data[7:0]` |
| Decoder | 조합회로, `rx_done`을 enable로 사용 |

### DUT 포트 (`uart_top`)

| 신호 | 방향 | 폭 | 설명 |
|---|:---:|:---:|---|
| `clk` | in | 1 | 100 MHz 시스템 클럭 |
| `rst` | in | 1 | 비동기 리셋 (active high) |
| `rx` | in | 1 | PC에서 들어오는 시리얼 입력 |
| `rx_data` | out | 8 | 수신 데이터 (RX 단독 판정을 위한 관찰 포트) |
| `rx_done` | out | 1 | 1 byte 수신 완료, 1 clk 펄스 |
| `pop` | out | 1 | 문자 수신마다 1 clk |
| `run_stop` | out | 1 | `'R'` / `'r'` 수신 시 1 clk |
| `clear` | out | 1 | `'C'` / `'c'` 수신 시 1 clk |
| `mode` | out | 1 | `'U'` / `'u'` 수신 시 1 clk |

### ASCII Decoder 진리표

| 수신 문자 | 출력 `{pop, run_stop, clear, mode}` |
|---|---|
| `'R'` 0x52 / `'r'` 0x72 | `1100` |
| `'C'` 0x43 / `'c'` 0x63 | `1010` |
| `'U'` 0x55 / `'u'` 0x75 | `1001` |
| 그 외 250개 값 | `1000` (pop만) |

## 2. 검증 계획

![plan](docs/images/test_plan.png)

시퀀스 3개로 **리셋 → 기능 전수 → 랜덤 조합** 순서로 검증합니다.

| # | Sequence | 목적 | 자극 | 기대 결과 |
|:---:|---|---|---|---|
| ① | `uart_reset_seq` | 수신 중 리셋 후 복구 | START, DATA, STOP, IDLE 구간 리셋 → 정상 프레임 (8개) | 리셋 프레임은 폐기, 다음 프레임은 정상 |
| ② | `uart_all_ascii_seq` | Decoder 진리표 전수 | 0x00 ~ 0xFF 256개, NORMAL 속도 | RX와 Decoder 출력 전부 일치 |
| ③ | `uart_rx_sequence` | baud 오차와 간격의 조합 | 랜덤 100개 : kind ±3 %, interval 0~651 clk | fail 0 |

**Pass 기준**: Scoreboard fail 0 · UVM_ERROR 0 (Assertion 포함) · Functional Coverage 100 %

### Baud 오차 ±3 % 근거

![baud](docs/images/baud_margin.png)

- 빠른 쪽: 마지막 bit(D7)를 8.5 bit + δ 시점에 샘플하므로 `9(1+e) > 8.5 + δ` → **e > −4.86 %**
- 느린 쪽: 9.5 bit에 IDLE로 복귀하므로 `9(1+e) < 9.5` → **e < +5.56 %**
- 허용 한계 −4.8 % ~ +5.5 %에서 마진을 두어 TB에서는 **±3 %** (`FASTER` / `NORMAL` / `SLOWER`)를 적용했습니다.

## 3. Testbench 구조

![tb](docs/images/tb_architecture.png)

| 컴포넌트 | 역할 |
|---|---|
| `uart_agent_in` (active) | `sqr` → `drv` (rx 시리얼 자극), `mon_in` (rx 라인에서 기대값 수집) |
| `uart_agent_out` (passive) | `mon_out` : `rx_done` 순간의 `rx_data`와 decoder 출력 수집, 리셋 이벤트 전달 |
| `uart_rx_scoreboard` | 기대 큐(`exp_q`)와 실측값 비교, RX / Decoder 실패를 따로 집계 |
| `uart_rx_coverage` | `imp_in` / `imp_out` 2포트로 입력과 출력 각각 샘플 |
| `uart_interface` | DUT 신호 + SVA 5개 + TB 전용 사이드밴드(`kind`, `interval`) |

### 동작 흐름

![flow](docs/images/tb_flow.png)

`mon_in`은 8.5 bit 시점에 기대값을 보내고(`write_in`), `mon_out`은 9.5 bit + δ 시점에 실측값을 보냅니다(`write_out`). 그래서 **기대값이 항상 먼저 도착**하고, 큐의 비교 순서가 보장됩니다.

## 4. Scoreboard · SVA · Coverage

### Scoreboard: RX와 Decoder를 따로 판정

![scb](docs/images/scoreboard.png)

- **CHK1 (RX)** : `rx_data == send_data`
- **CHK2 (Decoder)** : `{pop, run_stop, clear, mode} == ref_decode(실측 rx_data)`
- reference model에 기대값이 아닌 **실측 `rx_data`**를 넣습니다. 기대값을 넣으면 RX 오류 1개가 RX와 Decoder 둘 다 FAIL로 잡혀 원인을 알 수 없게 됩니다. 실측값을 넣으면 실패 위치를 `rx_fail` / `dec_fail`로 구분할 수 있습니다.
- 리셋 이벤트를 받으면 `exp_q`를 비우고(flush), 기대값이 없는데 `rx_done`이 오면 에러로 처리합니다.

```systemverilog
function bit [3:0] ref_decode(bit [7:0] ascii);  // {pop, run_stop, clear, mode}
    case (ascii)
        8'h52, 8'h72: return 4'b1100;  // R r
        8'h43, 8'h63: return 4'b1010;  // C c
        8'h55, 8'h75: return 4'b1001;  // U u
        default:      return 4'b1000;  // pop only
    endcase
endfunction
```

### SVA: 매 클럭 상시 감시

| ID | Property | 의미 |
|:---:|---|---|
| A1 | `rst \|-> rx_done==0 && rx_data==0 && rx_state==IDLE` | 리셋 시 초기값 |
| A2 | `rx_done \|=> !rx_done` | `rx_done`은 1 clk 펄스 |
| A3 | `pop == rx_done` | 수신마다 pop |
| A4 | `$onehot0({run_stop, clear, mode})` | 명령 출력은 최대 1개 |
| A5 | `!rx_done \|-> !(pop \|\| run_stop \|\| clear \|\| mode)` | 수신이 없으면 출력 0 |

A2~A5는 `disable iff (rst)`를 적용했고, 위반하면 `` `uvm_error ``로 UVM_ERROR에 집계됩니다.

### Functional Coverage

| covergroup | coverpoint | bins |
|---|---|---|
| `cg_in` | `cp_data` | 0x00 ~ 0xFF (256) |
| | `cp_kind` | FASTER / NORMAL / SLOWER |
| | `cp_interval` | 0 / 1~65 / 66~325 / 326~651 |
| | `cx_kind_interval` | kind × interval = 12 |
| `cg_out` | `cp_cmd` | run_stop / clear / mode / pop only |
| | `cp_char` | R r C c U u |
| `cg_rst` | `cp_rst_state` | 리셋 시점 FSM 상태 IDLE / START / DATA / STOP |

![sva cov](docs/images/sva_coverage.png)

## 5. 검증 결과

![result](docs/images/sim_result.png)

```
total_cnt    =  361
pass_cnt     =  361
fail_cnt     =    0
  - rx_fail  =    0
  - dec_fail =    0
reset_event  =    5
cg_in / cg_out / cg_rst = 100.00
UVM_ERROR : 0   UVM_FATAL : 0
```

**결과 수치 검산**

| 항목 | 근거 |
|---|---|
| 송신 364 | 리셋 8 + 전수 256 + 랜덤 100 |
| 비교 361 | 364 − 리셋으로 폐기된 3 (START, DATA, STOP 구간) |
| SCB_IN 362 | 364 − 8.5 bit 전에 중단된 2 (START, DATA 구간) |
| reset 5 | 전원 인가 1 + 리셋 시퀀스 4 |
| 378.3 ms | 364 × 1.0416 ms − 리셋으로 단축된 시간 + interval |

### Verdi 파형

**RX 동작**: 0x06 수신. bit 중앙 샘플로 LSB부터 채워지고, 완료 시 `rx_done`과 `pop`이 같은 클럭에 1 clk 펄스로 나옵니다.
![verdi rx](docs/images/verdi_rx.png)

**명령 출력**: R/r, C/c, U/u 6개 문자 모두 `rx_done`과 같은 클럭에 해당 명령만 1 clk 출력됩니다.
![verdi cmd](docs/images/verdi_cmd.png)

**리셋**: STOP 구간(9.25 bit)에서 리셋하면 8 bit를 다 받았어도 `rx_done` 없이 초기화되고, 다음 프레임은 정상 수신됩니다.
![verdi reset](docs/images/verdi_reset.png)

## 6. Troubleshooting

| 문제 | 원인 | 해결 |
|---|---|---|
| `mon_out`이 프레임당 2번 write | `@(rx_done)`이 상승과 하강 엣지 모두에 반응 | `posedge clk + 1ns`에서 `rx_done == 1`일 때만 샘플 |
| FASTER(−5 %) 랜덤에서 FAIL | start 검출 지연 δ 때문에 허용 한계가 −4.8 % | baud 오차를 ±3 %로 조정 (근거는 [2장](#baud-오차-3--근거)) |
| 큐의 기대값이 덮어써짐 | `seq_item` 객체 1개를 재사용 | 프레임마다 `create()`로 새 객체 생성 |
| 컴파일 실패, timeout | 소스 목록에 `.v` 누락, TIMEOUT 1 ms | `./*.v` 추가, TIMEOUT 2 s |

![ts](docs/images/troubleshooting.png)

## 7. 파일 구조

| 파일 | 설명 |
|---|---|
| `rtl/uart_top.v` | 검증용 DUT top (`baud_tick_gen` → `uart_rx` → `ascii_decoder`) |
| `rtl/baud_tick_gen.v` | 100 MHz → 153.6 kHz (9600 × 16) tick 생성 |
| `rtl/uart_rx.v` | UART 수신기 FSM (IDLE / START / DATA / STOP) |
| `rtl/ascii_decoder.v` | R / C / U 명령 디코더 (조합회로) |
| `tb/tb_rx_decoder_uvm.sv` | UVM TB 전체 (interface + SVA, seq_item, sequence 3종, driver, monitor 2종, agent 2종, scoreboard, coverage, env, test, tb top) |
| `docs/` | 발표 자료 PDF, README 이미지 |

```
├── rtl/
│   ├── uart_top.v
│   ├── baud_tick_gen.v
│   ├── uart_rx.v
│   └── ascii_decoder.v
├── tb/
│   └── tb_rx_decoder_uvm.sv
└── docs/
    ├── uart_rx_decoder_uvm_presentation.pdf
    └── images/
```

## 8. 실행 방법

Synopsys VCS와 Verdi 환경을 기준으로 합니다. 테스트 이름은 TB 안에서 `run_test("uvm_test_uart")`로 지정되어 있습니다.

```bash
# compile
vcs -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps \
    -debug_access+all -kdb +vcs+fsdbon \
    rtl/*.v tb/tb_rx_decoder_uvm.sv -top tb_uart_uvm -o simv

# run (결과 로그 끝에 Scoreboard / Coverage 리포트 출력)
./simv +UVM_VERBOSITY=UVM_LOW | tee sim.log

# waveform
verdi -ssf wave.fsdb &
```

실행 순서는 `uart_reset_seq` → `uart_all_ascii_seq` → `uart_rx_sequence`(랜덤 100개)입니다.

## 9. 결론 및 향후 과제

**결론**
- DUT 1개에 관찰 포트(`rx_data`, `rx_done`)를 두어 **RX와 Decoder를 블록별로 판정**하는 TB를 만들었습니다.
- Scoreboard fail 0, Assertion 5개 통과, Functional Coverage 100 %를 달성했습니다.
- baud 허용 오차를 직접 계산해 랜덤 자극의 범위를 근거 있게 정했습니다.

**향후 과제**
- 사이드밴드(`kind`, `interval`)를 없애고 monitor가 baud를 직접 측정하도록 변경
- framing error(stop bit = 0), false start(glitch) 시나리오 추가
- 같은 TB 구조를 UART TX, FIFO까지 확장해 [UART FIFO Loopback](#) 전체 검증
