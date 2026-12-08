# 4-Tap FIR Filter: VHDL RTL + SystemVerilog Verification

A fully parallel 4-tap FIR filter in VHDL, verified with a class-based SystemVerilog testbench: constrained-random stimulus, a reference-model scoreboard, SystemVerilog Assertions (SVA) and functional coverage.

![RTL](https://img.shields.io/badge/RTL-VHDL-blue) ![TB](https://img.shields.io/badge/TB-SystemVerilog-green) ![Target](https://img.shields.io/badge/FPGA-Cyclone%20IV%20E-lightgrey)

## Design

| | |
|---|---|
| Function | y[n] = h0·x[n] + h1·x[n-1] + h2·x[n-2] + h3·x[n-3] |
| Architecture | Fully parallel: 4 multipliers + adder tree, one sample per clock |
| Input / coefficients | 8-bit signed, h0..h3 = 1, 2, 3, 4 |
| Output | 18-bit signed: 16-bit products + 2 bits of growth for the 4-way sum, so it can't overflow |
| Output range | -1280 to +1270 |
| Control | `en` accepts a sample; `valid_out` pulses 1 clock later; `rst` is synchronous, active high |
| Target | Intel Cyclone IV E, Quartus Prime 16.0 |

The fully parallel architecture was chosen from a resource-variant analysis (sequencing graph, scheduling and binding of minimum-area vs. maximum-speed variants) for single-cycle throughput.

```mermaid
flowchart LR
    X["x[n]<br/>8-bit signed"] --> R1["d0"] --> R2["d1"] --> R3["d2"]
    X --> M0["× h0"]
    R1 --> M1["× h1"]
    R2 --> M2["× h2"]
    R3 --> M3["× h3"]
    M0 --> A1(("+"))
    M1 --> A1
    M2 --> A2(("+"))
    M3 --> A2
    A1 --> A3(("+"))
    A2 --> A3
    A3 --> Y["y_out reg<br/>18-bit signed"]
```

## Verification environment

```mermaid
flowchart LR
    G["Generator<br/>directed + constrained-random"] -->|mailbox| D["Driver"]
    D -->|"fir4_if (drv_cb)"| DUT["fir4 DUT"]
    DUT -->|"fir4_if (mon_cb)"| MON["Monitor"]
    MON -->|mailbox| SB["Scoreboard<br/>+ reference model"]
    SB --> COV["Functional coverage"]
    DUT -.-> SVA["SVA module"]
```

| File | Role |
|---|---|
| `tb/fir4_if.sv` | Interface with a driver clocking block (drive 1 ns after the edge) and a monitor clocking block (sample just before the edge), so testbench and DUT never race |
| `tb/fir4_tb_pkg.sv` | Transaction, generator, driver, monitor, scoreboard, coverage and environment classes |
| `tb/fir4_sva.sv` | Assertions and cover properties |
| `tb/tb_top.sv` | Clock, DUT, assertions, starts the test |

**Stimulus**
- Directed sequences: impulse (expect 1, 2, 3, 4, 0), step (expect 1, 3, 6, 10, 10), all +127 (expect +1270), all -128 (expect -1280), alternating +127/-128, flush to zero
- Constrained random: x weighted toward the corners (-128, -1, 0, 1, +127), `en` dropped about 15% of cycles, `rst` asserted about 2% of cycles mid-run

**Checking**
- The scoreboard runs a reference model of the filter and checks `y_out` and `valid_out` on every cycle, including idle cycles where `y_out` must hold
- Assertions:
  - reset clears the outputs
  - `valid_out` follows `en` by exactly one clock
  - `valid_out` never goes high without a sample
  - `y_out` holds while idle
  - no X/Z on the outputs
  - `y_out` stays within -1280..+1270
- PASS requires zero mismatches **and** a non-zero number of checked outputs, so a broken testbench can't pass by doing nothing

**Coverage**
- `cg_input`: 9 bins across the signed input range, plus sign transitions between consecutive samples
- `cg_output`: most negative, negative, zero, positive and most positive outputs
- `cg_control`: reset mid-run, idle cycles, 4 samples back to back, en on/off/on gaps

The checkers were themselves checked: deliberately introducing a wrong coefficient or a stuck `valid_out` into the design makes the scoreboard and assertions fail immediately.

## Results

| Metric | Result |
|---|---|
| Transactions | 2031 (31 directed + 2000 random) |
| Outputs checked | 1724 (cycles with valid_out = 1) |
| Scoreboard mismatches | 0 |
| Assertion failures | 0 (6 concurrent assertions) |
| Functional coverage (input / output / control) | 100% / 100% / 100% |
| Result | **PASS** (Siemens Questa 2025.2) |

**Test summary (Questa)**

![Test summary](docs/images/coverage.png)

**Directed tests: impulse and step response**

![Directed waveform](docs/images/waveform.png)

**Constrained-random stimulus in Questa** (values in hex). Near 8,100 ns `en` drops while x = 0x80 (-128): that sample is skipped, `valid_out` falls one clock later and `y_out` holds at 0x20e until the next accepted sample.

![Random waveform](docs/images/waveform_random.png)

## UVM testbench

The same verification plan rebuilt with UVM 1.2, in `uvm/`. It reuses the interface (`fir4_if`), the assertions (`fir4_sva`) and the design, and maps each part of the class-based testbench onto the UVM equivalent.

```mermaid
flowchart LR
    subgraph TEST["uvm_test (fir4_random_test)"]
      subgraph ENV["fir4_env"]
        subgraph AG["fir4_agent"]
          SQR["sequencer"] --> DRV["driver"]
          MON["monitor"]
        end
        SB["scoreboard<br/>+ reference model"]
        COV["coverage<br/>(uvm_subscriber)"]
      end
    end
    SEQ["sequences<br/>directed + random"] -.-> SQR
    DRV --> DUT["fir4 DUT"]
    DUT --> MON
    MON -->|analysis port| SB
    MON -->|analysis port| COV
```

| Class-based testbench | UVM testbench |
|---|---|
| `fir4_txn` | `fir4_seq_item` (`uvm_sequence_item`) |
| generator | `fir4_directed_seq`, `fir4_random_seq` (`uvm_sequence`) |
| mailbox | `uvm_sequencer` + `seq_item_port` |
| driver / monitor | `fir4_driver` (`uvm_driver`), `fir4_monitor` (`uvm_monitor`) |
| monitor → scoreboard mailbox | `uvm_analysis_port` broadcast to scoreboard and coverage |
| environment class | `fir4_env` (`uvm_env`) with `fir4_agent` (`uvm_agent`) |
| `+N` plusarg | tests chosen with `+UVM_TESTNAME`, virtual interface passed via `uvm_config_db` |

Tests: `fir4_directed_test` (directed sequences only) and `fir4_random_test` (directed + 2000 random, the default).

**UVM results**

| Metric | Result |
|---|---|
| Cycles checked | 2042 |
| Outputs checked | 1681 (cycles with valid_out = 1) |
| Scoreboard mismatches | 0 |
| UVM_WARNING / UVM_ERROR / UVM_FATAL | 0 / 0 / 0 |
| Functional coverage (input / output / control) | 100% / 100% / 100% |
| Result | **PASS** (Siemens Questa 2025.2, UVM 1.2) |

![UVM run summary](docs/images/uvm_summary.png)

![UVM topology](docs/images/uvm_topology.png)

## Repository layout

```
rtl/             fir4.vhd           the design (VHDL)
                 fir4.sv            cycle-identical SystemVerilog port, for single-language simulators
tb/              fir4_if.sv, fir4_tb_pkg.sv, fir4_sva.sv, tb_top.sv   class-based testbench
uvm/             fir4_seq_item.sv, fir4_sequences.sv, fir4_agent.sv,
                 fir4_scoreboard.sv, fir4_coverage.sv, fir4_env.sv,
                 fir4_tests.sv, fir4_uvm_pkg.sv, tb_top_uvm.sv      UVM testbench
                 fir4_tb.vhd        original directed VHDL testbench (impulse + step)
sim/             run.do             Questa/ModelSim: VHDL design + SV testbench
                 run_uvm.do         Questa: VHDL design + UVM testbench
                 run_ghdl.sh        GHDL: directed VHDL testbench
eda_playground/      design.sv, testbench.sv   class-based testbench for EDA Playground
eda_playground_uvm/  design.sv, testbench.sv   UVM testbench for EDA Playground
docs/images/     waveform and coverage screenshots
```

## How to run

**EDA Playground (free, browser)**
1. Go to edaplayground.com and log in. Set *Testbench + Design* to SystemVerilog/Verilog and the simulator to **Siemens Questa** (needs a validated account). Aldec Riviera-PRO also works, but its free licence blocks concurrent assertions, so add `+define+NO_SVA` under Compile Options.
2. Paste `eda_playground/testbench.sv` into the left pane and `eda_playground/design.sv` into the right pane.
3. Tick *Open EPWave after run*, then click **Run**. The summary at the end of the log shows pass/fail and coverage.

**UVM on EDA Playground:** same steps with the files in `eda_playground_uvm/`, plus select **UVM 1.2** under *Libraries*. Choose a test by adding `+UVM_TESTNAME=fir4_directed_test` to *Run Options*.

**Questa / ModelSim (full version, mixed language)**
```
cd sim
vsim -c -do run.do       # class-based testbench
vsim -c -do run_uvm.do   # UVM testbench
```

**GHDL (free, Linux/WSL)**, directed VHDL testbench only
```
cd sim && bash run_ghdl.sh && gtkwave fir4.vcd
```

Note: the free ModelSim-Altera / Questa Starter editions that ship with Quartus don't support randomization, assertions or functional coverage, so they can only run the directed VHDL testbench.

## Next steps

- Parameterize the tap count and coefficients
- A pipelined variant compared for Fmax and resource use

## Credits

RTL developed with Sulav Pandey for EE8208 (Architectural Synthesis and Design of Digital Systems) at Toronto Metropolitan University. SystemVerilog verification environment by Harkartik Singh.
