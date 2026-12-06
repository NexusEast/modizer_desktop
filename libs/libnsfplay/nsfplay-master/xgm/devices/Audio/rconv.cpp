#include "rconv.h"
#include "../CPU/nes_cpu.h"
#include "../Sound/nes_dmc.h"
#include "../Sound/nes_mmc5.h"
#include <cmath>
#include <cstring>

namespace xgm{

#define PI (3.14159265358979323846)
#define PRECISION 24
#define KAISER_BETA 6.5
#define SINC_CUTOFF_RATIO 0.435

static double bessel_i0(double x)
{
  double sum = 1.0;
  double term = 1.0;
  double half_x = x * 0.5;
  double half_x2 = half_x * half_x;
  for (int k = 1; k < 32; k++)
  {
    term *= half_x2 / (double(k) * double(k));
    sum += term;
    if (term < 1e-15 * sum) break;
  }
  return sum;
}

RateConverter::RateConverter () : target(NULL), clock(0.0), rate(0.0), mult(1),
	half_len(0), write_pos(0), clocks(0),
	cpu(NULL), dmc(NULL), mmc5(NULL), cpu_clocks(0), cpu_rest(0),
	fast_skip(true)
{
  std::memset(tap, 0, sizeof(tap));
  std::memset(hr, 0, sizeof(hr));
  std::memset(hri, 0, sizeof(hri));
}

RateConverter::~RateConverter ()
{
}

void RateConverter::Attach (IRenderable * t)
{ 
  target = t;
}

void RateConverter::Configure ()
{
  if (clock > 0.0 && rate > 0.0)
  {
    mult = (int)(clock / rate);
    if (mult < 2) mult = 1;
    if (mult > MAX_MULT) mult = MAX_MULT;

    if (mult <= 1)
    {
      half_len = 0;
      hr[0] = 1.0;
      hri[0] = (INT64(1) << PRECISION);
    }
    else
    {
      half_len = FILTER_HALF_SAMPLES * mult;
      if (half_len > MAX_HALF_TAPS) half_len = MAX_HALF_TAPS;

      // Kaiser-windowed sinc low-pass decimation kernel:
      // flat passband up to ~14 kHz and ~-69 dB alias rejection above 26 kHz at 44.1 kHz.
      const double fc_os = SINC_CUTOFF_RATIO / double(mult);
      const double inv_i0_beta = 1.0 / bessel_i0(KAISER_BETA);

      hr[0] = 2.0 * fc_os;
      double gain = hr[0];
      for (int i = 1; i <= half_len; i++)
      {
        const double x = 2.0 * PI * fc_os * double(i);
        const double sinc_val = std::sin(x) / (PI * double(i));
        const double r = double(i) / double(half_len);
        const double w_arg = 1.0 - r * r;
        const double win = (w_arg > 0.0) ? (bessel_i0(KAISER_BETA * std::sqrt(w_arg)) * inv_i0_beta) : inv_i0_beta;
        hr[i] = sinc_val * win;
        gain += hr[i] * 2.0;
      }

      const double scale = double(INT64(1) << PRECISION);
      INT64 int_sum = 0;
      for (int i = 0; i <= half_len; i++)
      {
        hr[i] /= gain;
        hri[i] = INT64(std::llround(hr[i] * scale));
        int_sum += (i == 0) ? hri[i] : (hri[i] * 2);
      }
      // Adjust center tap so fixed-point DC gain is exact unity.
      hri[0] += (INT64(1) << PRECISION) - int_sum;
    }

    std::memset(tap, 0, sizeof(tap));
    write_pos = 0;
  }
}

void RateConverter::Reset ()
{
  clocks = 0; // cancel any pending ticks
  cpu_clocks = 0;
  cpu_rest = 0;
  Configure();
}

// ”{—¦‚ÍŠï””{‚Ì‚Ý
void RateConverter::SetClock (double c)
{
  clock = c;
}

void RateConverter::SetRate (double r)
{
  rate = r;
}

void RateConverter::Tick (UINT32 clocks_)
{
  assert (target);
  clocks += clocks_;
}

UINT32 RateConverter::Render (INT32 b[2])
{
  return FastRender(b);
}

void RateConverter::ClockCPU(int c)
{
	int real_cpu_clocks = 0;
	if (cpu)
	{
		cpu_rest += c;
		if (cpu_rest > 0)
		{
			real_cpu_clocks = cpu->Exec(cpu_rest);
			cpu_rest -= real_cpu_clocks;
		}
	}
	if (dmc) dmc->TickFrameSequence(real_cpu_clocks);
	if (mmc5) mmc5->TickFrameSequence(real_cpu_clocks);
}

void RateConverter::Skip ()
{
	if (fast_skip) // behaves like quality=1, fine except for rare cases that need sub-sample synchronization
	{
		ClockCPU(cpu_clocks);
		target->Tick(clocks);
		cpu_clocks = 0;
		clocks = 0;
	}
	else // divide clock ticks among samples evenly
	{
		int mclocks = 0;
		int mcclocks = 0;
		for(int i=1; i<=mult; i++)
		{
			// CPU first
			mcclocks += cpu_clocks;
			if (mcclocks >= mult)
			{
				int sub_clocks = mcclocks / mult;
				ClockCPU(sub_clocks);
				mcclocks -= (sub_clocks * mult);
			}

			// Audio devices second
			mclocks += clocks;
			if (mclocks >= mult)
			{
				int sub_clocks = mclocks / mult;
				target->Tick(sub_clocks);
				mclocks -= (sub_clocks * mult);
			}

			// Render is skipped
			//target->Skip(); // Should do this, but nothing currently requires it (see also: mixer.h)
		}
		assert (mclocks == 0); // all clocks must be used
		assert (mcclocks == 0);
		clocks = 0;
		cpu_clocks = 0;
	}
}

// Input range is approximately -32768..+32767
inline UINT32 RateConverter::FastRender (INT32 b[2])
{
  assert (target);

  if (mult <= 1)
  {
    if (cpu_clocks > 0) ClockCPU(cpu_clocks);
    if (clocks > 0) target->Tick(clocks);
    clocks = 0;
    cpu_clocks = 0;
    target->Render(b);
    return 2;
  }

  INT32 t[2];

  // divide clock ticks among samples evenly
  int mclocks = 0;
  int mcclocks = 0;
  for(int i=1; i<=mult; i++)
  {
    // CPU first
    mcclocks += cpu_clocks;
    if (mcclocks >= mult)
    {
      int sub_clocks = mcclocks / mult;
      ClockCPU(sub_clocks);
      mcclocks -= (sub_clocks * mult);
    }

    // Audio devices second
    mclocks += clocks;
    if (mclocks >= mult)
    {
      int sub_clocks = mclocks / mult;
      target->Tick(sub_clocks);
      mclocks -= (sub_clocks * mult);
    }

    target->Render(t);
    write_pos = (write_pos + 1) & RING_MASK;
    tap[0][write_pos] = t[0];
    tap[1][write_pos] = t[1];
  }
  assert (mclocks == 0); // all clocks must be used
  assert (mcclocks == 0);
  clocks = 0;
  cpu_clocks = 0;

  const int center = (write_pos - half_len) & RING_MASK;
  INT64 out0 = hri[0] * tap[0][center];
  INT64 out1 = hri[0] * tap[1][center];

  for(int i=1; i<=half_len; i++)
  {
    const int pos_a = (center + i) & RING_MASK;
    const int pos_b = (center - i) & RING_MASK;
    const INT64 coeff = hri[i];
    out0 += coeff * (INT64(tap[0][pos_a]) + INT64(tap[0][pos_b]));
    out1 += coeff * (INT64(tap[1][pos_a]) + INT64(tap[1][pos_b]));
  }

  const INT64 round_bias = INT64(1) << (PRECISION - 1);
  b[0] = INT32((out0 + round_bias) >> PRECISION);
  b[1] = INT32((out1 + round_bias) >> PRECISION);

  return 2;
}

}//namespace xgm