//+------------------------------------------------------------------+
//|                        Test_AngleBug.mq5                         |
//|                                                                  |
//|  Test script to verify the bug fix in GetAngleDeg function.      |
//+------------------------------------------------------------------+
#property script_show_inputs

// --- Test Inputs ---
input double Test_Fast_MA = 1.08550; // Example Fast MA value
input double Test_Slow_MA = 1.08500; // Example Slow MA value
input double Test_Point   = 0.00001; // Example _Point for a 5-digit broker

//+------------------------------------------------------------------+
//| Buggy version of the GetAngleDeg function from Signal5.mq5       |
//+------------------------------------------------------------------+
double GetAngleDeg_Buggy(double fast, double slow, int bars, double point_val)
{
   double rise = fast - slow;
   double run = (double)bars;
   if(run == 0.0) return 0.0;
   double angleRad = atan(rise / run);
   return MathAbs(angleRad * 180.0 / M_PI);
}

//+------------------------------------------------------------------+
//| Fixed version of the GetAngleDeg function                        |
//+------------------------------------------------------------------+
double GetAngleDeg_Fixed(double fast, double slow, int bars, double point_val)
{
   // The rise is normalized by the point size
   double rise = (fast - slow) / point_val;
   double run = (double)bars;
   if(run == 0.0) return 0.0;
   double angleRad = atan(rise / run);
   return MathAbs(angleRad * 180.0 / M_PI);
}

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   Print("--- Verifying Bug in GetAngleDeg ---");

   // --- Test Case 1: Small difference between MAs ---
   double fast_ma = Test_Fast_MA; // e.g., 1.08550
   double slow_ma = Test_Slow_MA; // e.g., 1.08500
   double diff = fast_ma - slow_ma; // 0.00050

   PrintFormat("Test Case 1: FastMA=%.5f, SlowMA=%.5f, Diff=%.5f", fast_ma, slow_ma, diff);

   // Call the buggy function
   double buggy_angle = GetAngleDeg_Buggy(fast_ma, slow_ma, 1, Test_Point);
   PrintFormat("  -> Buggy Angle: %.4f degrees", buggy_angle);

   // Call the fixed function
   double fixed_angle = GetAngleDeg_Fixed(fast_ma, slow_ma, 1, Test_Point);
   PrintFormat("  -> Fixed Angle: %.4f degrees", fixed_angle);

   Print("\n--- Verification ---");
   double min_angle_deg = 60.0;
   PrintFormat("Assuming MinAngleDeg = %.1f", min_angle_deg);
   PrintFormat("Buggy version passes filter (angle >= %.1f): %s", min_angle_deg, (buggy_angle >= min_angle_deg ? "YES" : "NO"));
   PrintFormat("Fixed version passes filter (angle >= %.1f): %s", min_angle_deg, (fixed_angle >= min_angle_deg ? "YES" : "NO"));

   Print("\n--- Explanation ---");
   Print("The buggy version produces a near-zero angle because it doesn't normalize the price difference.");
   Print("The fixed version normalizes the difference by the Point size, resulting in a meaningful angle.");
   Print("A difference of 50 points (0.00050) results in an angle of ~88.85 degrees, which can now be correctly evaluated against the threshold.");
}
//+------------------------------------------------------------------+
