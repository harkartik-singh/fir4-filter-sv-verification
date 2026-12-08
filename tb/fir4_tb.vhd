----------------------------------------------------------------------------------
-- fir4_tb.vhd
-- Self-checking testbench for fir4.
-- Test 1: impulse (1,0,0,0,...) -> output must be the coefficient sequence h0,h1,h2,h3,0
-- Test 2: step input, values reported for inspection.
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity fir4_tb is
end entity;

architecture sim of fir4_tb is

    signal clk       : std_logic := '0';
    signal rst       : std_logic := '0';
    signal en        : std_logic := '0';
    signal x_in      : std_logic_vector(7 downto 0)  := (others => '0');
    signal y_out     : std_logic_vector(17 downto 0);
    signal valid_out : std_logic;

begin

    uut: entity work.fir4
        port map (clk => clk, rst => rst, en => en,
                  x_in => x_in, y_out => y_out, valid_out => valid_out);

    -- 20 ns clock
    clk_gen: process
    begin
        clk <= '0'; wait for 10 ns;
        clk <= '1'; wait for 10 ns;
    end process;

    stim: process

        -- Apply one sample (en high for one clock) and check y_out against expected.
        procedure sample(val : integer; expected : integer; name : string) is
        begin
            x_in <= std_logic_vector(to_signed(val, 8));
            en   <= '1';
            wait until rising_edge(clk);
            en   <= '0';
            wait for 1 ns;  -- let registered y_out settle
            if to_integer(signed(y_out)) = expected then
                report "PASS: " & name & " y=" & integer'image(to_integer(signed(y_out)));
            else
                report "FAIL: " & name & " y=" & integer'image(to_integer(signed(y_out))) &
                       " expected " & integer'image(expected) severity error;
            end if;
        end procedure;

    begin
        rst <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        rst <= '0';

        -- Impulse response = coefficients (h0=1, h1=2, h2=3, h3=4).
        sample(1, 1, "impulse h0");
        sample(0, 2, "impulse h1");
        sample(0, 3, "impulse h2");
        sample(0, 4, "impulse h3");
        sample(0, 0, "impulse tail");

        -- Step input = 1,1,1,1,... running sum of coefficients: 1,3,6,10,10,...
        sample(1, 1,  "step 1");
        sample(1, 3,  "step 2");
        sample(1, 6,  "step 3");
        sample(1, 10, "step 4");
        sample(1, 10, "step 5");

        report "All tests complete.";
        wait;
    end process;

end architecture sim;
