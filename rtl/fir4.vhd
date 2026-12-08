----------------------------------------------------------------------------------
-- fir4.vhd
-- 4-tap FIR filter:  y[n] = h0*x[n] + h1*x[n-1] + h2*x[n-2] + h3*x[n-3]
-- Variant implemented: fully parallel (4 multipliers + adder tree), 1 sample/en.
--   x_in  : 8-bit signed sample
--   coeffs: 8-bit signed constants (change h0..h3 below)
--   y_out : 18-bit signed (full precision: 16-bit products + 2 bits of sum growth)
-- Latency: y_out is valid 1 clock after each accepted sample (en = '1').
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity fir4 is
    Port ( clk       : in  STD_LOGIC;
           rst       : in  STD_LOGIC;                     -- synchronous, active high
           en        : in  STD_LOGIC;                     -- '1' = accept a new input sample
           x_in      : in  STD_LOGIC_VECTOR(7 downto 0);  -- signed sample
           y_out     : out STD_LOGIC_VECTOR(17 downto 0); -- signed filtered output
           valid_out : out STD_LOGIC);                    -- '1' the cycle y_out is updated
end fir4;

architecture Behavioral of fir4 is

    -- Coefficients (signed). Change these to set the filter response.
    constant h0 : signed(7 downto 0) := to_signed(1, 8);
    constant h1 : signed(7 downto 0) := to_signed(2, 8);
    constant h2 : signed(7 downto 0) := to_signed(3, 8);
    constant h3 : signed(7 downto 0) := to_signed(4, 8);

    -- Delay line: d0 = x[n-1], d1 = x[n-2], d2 = x[n-3] after each accepted sample.
    signal d0, d1, d2 : signed(7 downto 0);

begin

    process(clk)
        variable xs : signed(7 downto 0);
        variable acc : signed(17 downto 0);
    begin
        if rising_edge(clk) then
            if rst = '1' then
                d0        <= (others => '0');
                d1        <= (others => '0');
                d2        <= (others => '0');
                y_out     <= (others => '0');
                valid_out <= '0';
            elsif en = '1' then
                xs := signed(x_in);

                -- Adder tree over the four products (each product is 16-bit,
                -- resized to 18 so the 4-way sum cannot overflow).
                acc := resize(h0 * xs, 18) + resize(h1 * d0, 18) +
                       resize(h2 * d1, 18) + resize(h3 * d2, 18);

                y_out     <= std_logic_vector(acc);
                valid_out <= '1';

                -- Shift the delay line: new x[n] enters, oldest tap drops off.
                d2 <= d1;
                d1 <= d0;
                d0 <= xs;
            else
                valid_out <= '0';   -- no new sample this cycle
            end if;
        end if;
    end process;

end Behavioral;
