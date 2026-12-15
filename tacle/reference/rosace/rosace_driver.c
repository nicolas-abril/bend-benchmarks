/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's rosace
   (tacle/tacle-bench @ c6a0d73e47, bench/parallel/rosace/threadN/: ros_thN.c,
   common.c, common.h, io.c, assemblage.c, assemblage_includes.c; math_all.c is
   #included unchanged from thread1/, as are the headers).
   One driver for the five thread programs: ./a.out THREAD RUNS runs program
   threadTHREAD (ros_thTHREAD.c's loop, 60,000 steps) RUNS times and prints what
   tacle/rosace/threadTHREAD/main.bend prints.
   Changed (marked "changed"):
   - The program is in float: types.h's USE_FLOAT is defined, the buffers that
     assemblage.c declares double are float, and the double constants that
     enter arithmetic (delta_th_eq, delta_e_eq, 1.0, 2.0, 0.5, 26350.0) are
     float literals, so every operation is a float operation, as in the Bend
     ports. Static initialisers stay as they were (a double literal rounded to
     float once).
   - math_all.c's functions are renamed (rosace_cosf, ..) so that cc does not
     take them for libm's and fold or replace them; their code is unchanged.
   - Every function's static state is reset at the start of each run (a block
     marked "changed" that compares a generation counter), and so are the
     globals (rosace_reset_globals), so every run is a fresh simulation.
   - Run k sets the commands from k: thread 1 the airspeed command
     Va_c = 0.25 * k (m/s above Va_eq), threads 2..5 the altitude command
     ROSACE_update_altitude_command( 11000 - 0.5 * ( k % 13 ) ) (11000 in
     run 0, as TACLeBench). Thread 2's aircraft, alone, tumbles chaotically;
     with these 13 commands it stays bounded (|theta| < 25 rad), while some
     others (11000 - 0.5 * 13 on) blow up to inf and NaN. Threads 3, 4 and 5
     read no command (see the notes): their output does not depend on the run.
   - On stderr: the largest |argument| of sinf/cosf over all runs (fdlibm's
     large-argument reduction, __kernel_rem_pio2f, starts above 2^7 * pi / 2
     = 201.06; the Bend port does not port it).
   - The actuator outputs output_delta_th_c / output_delta_e_c (empty in
     TACLeBench) fold their argument into the hash, and at the end of every
     run the values the thread hands to other threads are folded in too:
     h = h * 31 + (the float's IEEE bits), 32-bit.
   - Only the 100 Hz filters and the 50 Hz controllers the task set uses are
     kept from assemblage_includes.c (the 50/33/25 Hz filter and 33/25/10 Hz
     controller variants are never called); the dead static Time of
     aircraft_dynamics is dropped.
   Build: cc -O2 rosace_driver.c -lm; run: ./a.out THREAD RUNS.
   Licence: LGPL-2.1-or-later, as rosace is (the Prelude / SchedMCore notice
   below); math_all.c keeps Sun's fdlibm notice. */

#pragma STDC FP_CONTRACT OFF

#include <stdio.h>
#include <stdlib.h>

/* changed: the program in float */
#define USE_FLOAT

/* changed: math_all.c's names, renamed */
#define acosf   rosace_acosf
#define atanf   rosace_atanf
#define ceilf   rosace_ceilf
#define cosf    rosace_cosf
#define fabsf   rosace_fabsf
#define isinff  rosace_isinff
#define expf    rosace_expf
#define erff    rosace_erff
#define powf    rosace_powf
#define sqrtf   rosace_sqrtf
#define log10f  rosace_log10f
#define logf    rosace_logf
#define sinf    rosace_sinf
#define floorf  rosace_floorf
#define srandom rosace_srandom
#define random  rosace_random

#include "thread1/math_all.c"

#include "thread1/types.h"
#include "thread1/assemblage_includes.h"
#include "thread1/assemblage.h"

/* changed: float constants */
#undef delta_th_eq
#undef delta_e_eq
#define delta_th_eq (1.5868660794926f)
#define delta_e_eq (0.012009615652468f)

/* changed: the largest |argument| of sinf/cosf (NaN if one was NaN) */
static float rosace_maxarg = 0;
static void rosace_arg( float x )
{
  float a = x < 0 ? -x : x;
  if ( !( a <= rosace_maxarg ) )
    rosace_maxarg = a;
}

/* changed: the run generation and the hash */
static int rosace_gen = 0;
static unsigned rosace_hash = 0;
static void rosace_fold( float x )
{
  union { float f; unsigned u; } v;
  v.f = x;
  rosace_hash = rosace_hash * 31u + v.u;
}

/* ------------------------------------------------------------------------
   common.h
   ------------------------------------------------------------------------ */

output_t outs;
uint64_t step_simu;
uint64_t max_step_simu;

struct nonencoded_task_params *tasks;

void rosace_init( void );
void copy_output_vars( output_t *v, uint64_t step );

#define CALL( val ) tasks[ (val) ].ne_t_body( NULL )

/* ------------------------------------------------------------------------
   assemblage_includes.c
   ------------------------------------------------------------------------ */

#define MATH_COS cosf
#define MATH_SIN sinf
#define pow powf
#define atan atanf
#define sin sinf
#define sqrt sqrtf

/* Period/Frequency of the nodes */
const REAL_TYPE dt       = 1.0f / 200.0;
const REAL_TYPE dt_de    = 1.0 / 200.0;
const REAL_TYPE dt_dx    = 1.0 / 200.0;

/* Controller parameters */
/* Altitude hold */
const REAL_TYPE Kp_h       = 0.1014048;
const REAL_TYPE Ki_h       = 0.0048288;
const REAL_TYPE h_switch   = 50.0;

// Setpoint commands
REAL_TYPE Vz_c     = -2.5;
REAL_TYPE Va_c     =  0.0;
REAL_TYPE h_c      =  10000;

/* Va Speed controller */
const REAL_TYPE K1_intVa =   0.049802610664357;
const REAL_TYPE K1_Va     = -0.486813084356079;
const REAL_TYPE K1_Vz     = -0.077603095495388;
const REAL_TYPE K1_q      = 21.692383376322041;

/* Vz Speed controller */
const REAL_TYPE K2_intVz   = 0.000627342822264;
const REAL_TYPE K2_Vz     = -0.003252836726554;
const REAL_TYPE K2_q       = 0.376071446897134;
const REAL_TYPE K2_az     = -0.001566907423747;

/* Trimming parameters */
const REAL_TYPE h_eq        = 10000.0;
const REAL_TYPE Va_eq       = 230.0;
const REAL_TYPE Vz_eq       = 0.0;
const REAL_TYPE alpha_eq    = 0.026485847681737;
const REAL_TYPE theta_eq  = 0.026485847681737;

/* Atmosphere parameters */
const REAL_TYPE rho0   = 1.225;
const REAL_TYPE g0     = 9.80665;
const REAL_TYPE T0_0   = 288.15;
const REAL_TYPE T0_h  = -0.0065;
const REAL_TYPE Rs     = 287.05;

/* Aircraft parameters */
const REAL_TYPE masse       = 57837.5;
const REAL_TYPE I_y         = 3781272.0;
const REAL_TYPE S          =  122.6;
const REAL_TYPE cbar        = 4.29;
const REAL_TYPE CD_0        = 0.016;
const REAL_TYPE CD_alpha    = 2.5;
const REAL_TYPE CD_deltae   = 0.05;
const REAL_TYPE CL_alpha    = 5.5;
const REAL_TYPE CL_deltae   = 0.193;
const REAL_TYPE alpha_0    = -0.05;
const REAL_TYPE Cm_0        = 0.04;
const REAL_TYPE Cm_alpha   = -0.83;
const REAL_TYPE Cm_deltae  = -1.5;
const REAL_TYPE Cm_q       = -30;


/* Va filter 100 Hz */
REAL_TYPE
Va_filter_100( REAL_TYPE Va )
{
  static REAL_TYPE y  = 0.0;
  static REAL_TYPE x1 = 0.0;
  static REAL_TYPE x2 = 0.0;
  static REAL_TYPE x1_tmp = 0.0;
  static REAL_TYPE x2_tmp = 0.0;
  static unsigned short debut = 1;
  /* 100 Hz coefficients */
  static REAL_TYPE a0 = 0.956543675476034;
  static REAL_TYPE a1 = -1.955578398054313;
  static REAL_TYPE b0 = 0.000479064865372430;
  static REAL_TYPE b1 =  0.000486212556348925;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; y = x1 = x2 = x1_tmp = x2_tmp = 0.0; debut = 1; /* changed */
  }                                                            /* changed */

  if ( debut ) {
    debut  = 0;
    x1     = Va_eq * ( 1.0f + a1 - b1 );                       /* changed: 1.0f */
    x2     = Va_eq;
  }
  // Output
  y = x2;
  // State
  x1_tmp =     - a0 * x2 + b0 * Va;
  x2_tmp =  x1 - a1 * x2 + b1 * Va;
  // Update
  x1 = x1_tmp;
  x2 = x2_tmp;

  return y;
} /* end of Va filter 100 Hz */


/* Vz filter 100 Hz */
REAL_TYPE
Vz_filter_100( REAL_TYPE Vz )
{
  static REAL_TYPE y  = 0.0;
  static REAL_TYPE x1 = 0.0;
  static REAL_TYPE x2 = 0.0;
  static REAL_TYPE x1_tmp = 0.0;
  static REAL_TYPE x2_tmp = 0.0;
  static unsigned short debut = 1;
  /* 100 Hz coefficients */
  static REAL_TYPE a0 = 0.956543675476034;
  static REAL_TYPE  a1 = -1.955578398054313;
  static REAL_TYPE b0 = 0.000479064865372430;
  static REAL_TYPE  b1 =  0.000486212556348925;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; y = x1 = x2 = x1_tmp = x2_tmp = 0.0; debut = 1; /* changed */
  }                                                            /* changed */

  if ( debut ) {
    debut  = 0;
    x1     = 0.0;
    x2     = 0.0;
  }
  // Output
  y = x2;
  // State
  x1_tmp =     - a0 * x2 + b0 * Vz;
  x2_tmp =  x1 - a1 * x2 + b1 * Vz;
  // Update
  x1 = x1_tmp;
  x2 = x2_tmp;

  return y;
} /* end of Vz filter 100 Hz */


/* q filter 100 Hz */
REAL_TYPE
q_filter_100( REAL_TYPE q )
{
  static REAL_TYPE y  = 0.0;
  static REAL_TYPE x1 = 0.0;
  static REAL_TYPE x2 = 0.0;
  static REAL_TYPE x1_tmp = 0.0;
  static REAL_TYPE x2_tmp = 0.0;
  static unsigned short debut = 1;
  /* 100 Hz coefficients */
  static REAL_TYPE a0 = 0.766000101841272;
  static REAL_TYPE a1 = -1.734903205885821;
  static REAL_TYPE b0 = 0.014857648981438;
  static REAL_TYPE b1 =  0.016239246974013;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; y = x1 = x2 = x1_tmp = x2_tmp = 0.0; debut = 1; /* changed */
  }                                                            /* changed */

  if ( debut ) {
    debut  = 0;
    x1     = 0.0;
    x2     = 0.0;
  }
  // Output
  y = x2;
  // State
  x1_tmp =     - a0 * x2 + b0 * q;
  x2_tmp =  x1 - a1 * x2 + b1 * q;
  // Update
  x1 = x1_tmp;
  x2 = x2_tmp;

  return y;
} /* end of q filter 100 Hz */


/* az filter 100 Hz */
REAL_TYPE
az_filter_100( REAL_TYPE az )
{
  static REAL_TYPE y  = 0.0;
  static REAL_TYPE x1 = 0.0;
  static REAL_TYPE x2 = 0.0;
  static REAL_TYPE x1_tmp = 0.0;
  static REAL_TYPE x2_tmp = 0.0;
  static unsigned short debut = 1;
  /* 100 Hz coefficient */
  static REAL_TYPE a0 = 0.411240701442774;
  static REAL_TYPE a1 = -1.158045899830964;
  static REAL_TYPE b0 = 0.107849979167580;
  static REAL_TYPE b1 =  0.145344822444230;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; y = x1 = x2 = x1_tmp = x2_tmp = 0.0; debut = 1; /* changed */
  }                                                            /* changed */

  if ( debut ) {
    debut  = 0;
    x1     = 0.0;
    x2     = 0.0;
  }
  // Output
  y = x2;
  // State
  x1_tmp =     - a0 * x2 + b0 * az;
  x2_tmp =  x1 - a1 * x2 + b1 * az;
  // Update
  x1 = x1_tmp;
  x2 = x2_tmp;

  return y;
} /* end of az filter 100 Hz */


/* h filter 100 Hz*/
REAL_TYPE
h_filter_100( REAL_TYPE h )
{
  static REAL_TYPE y  = 0.0;
  static REAL_TYPE x1 = 0.0;
  static REAL_TYPE x2 = 0.0;
  static REAL_TYPE x1_tmp = 0.0;
  static REAL_TYPE x2_tmp = 0.0;
  static unsigned short debut = 1;
  /* 100 Hz coefficients */
  static REAL_TYPE a0 = 0.766000101841272;
  static REAL_TYPE a1 = -1.734903205885821;
  static REAL_TYPE b0 = 0.014857648981438;
  static REAL_TYPE b1 =  0.016239246974013;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; y = x1 = x2 = x1_tmp = x2_tmp = 0.0; debut = 1; /* changed */
  }                                                            /* changed */

  if ( debut ) {
    debut  = 0;
    x1     = h_eq * ( 1.0f + a1 - b1 );                        /* changed: 1.0f */
    x2     = h_eq;
  }
  // Output
  y = x2;
  // State
  x1_tmp =     - a0 * x2 + b0 * h;
  x2_tmp =  x1 - a1 * x2 + b1 * h;
  // Update
  x1 = x1_tmp;
  x2 = x2_tmp;

  return y;
} /* end of h filter 100 Hz */


/* Altitude hold controller 50 Hz */

REAL_TYPE
altitude_hold_50( REAL_TYPE h_f, REAL_TYPE h_c )
{
  static REAL_TYPE y = 0.0;
  static REAL_TYPE Ts_h = 1.0 / 50.0;
  static REAL_TYPE integrator = 532.2730285;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; y = 0.0; integrator = 532.2730285;       /* changed */
  }                                                            /* changed */

  if ( ( h_f - h_c ) < -50 ) {
    // Output
    y = Vz_c;
  } else
    if ( ( h_f - h_c ) > 50 ) {
      // Output
      y = -Vz_c;
    } else {
      // Output
      y = Kp_h * ( h_f - h_c ) + Ki_h * integrator;
      // State
      integrator += Ts_h * ( h_f - h_c );
    }

  return y;
}


/* Va Speed controller 50 Hz */
REAL_TYPE
Va_control_50( REAL_TYPE Va_f, REAL_TYPE Vz_f, REAL_TYPE q_f, REAL_TYPE Va_c )
{
  static REAL_TYPE y = 0.0;
  static REAL_TYPE Ts_K1 = 1.0 / 50.0;
  static REAL_TYPE integrator = 0.0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; y = 0.0; integrator = 0.0;               /* changed */
  }                                                            /* changed */

  // Output
  y = K1_intVa * integrator + K1_Va * ( Va_f - Va_eq ) + K1_Vz * Vz_f
      + K1_q * q_f + delta_th_eq;
  // State
  integrator += Ts_K1 * ( Va_c - Va_f + Va_eq );

  return y;
}


/* Vz Speed controller 50 Hz */
REAL_TYPE
Vz_control_50( REAL_TYPE Vz_f, REAL_TYPE Vz_c, REAL_TYPE q_f, REAL_TYPE az_f )
{
  static REAL_TYPE y = 0.0;
  static REAL_TYPE Ts_K2 = 1.0 / 50.0;
  static REAL_TYPE integrator = 0.0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; y = 0.0; integrator = 0.0;               /* changed */
  }                                                            /* changed */

  // Output
  y = K2_intVz * integrator + K2_Vz * Vz_f + K2_q * q_f + K2_az * az_f
      + delta_e_eq;
  // State
  integrator += Ts_K2 * ( Vz_c - Vz_f );

  return y;
}


/* Engine */
REAL_TYPE
engine( REAL_TYPE delta_th_c )
{

  static REAL_TYPE y      = delta_th_eq;
  static REAL_TYPE x1     = delta_th_eq;
  static REAL_TYPE x1_dot = 0.0;
  static REAL_TYPE tau    = 0.75;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; y = x1 = delta_th_eq; x1_dot = 0.0;      /* changed */
  }                                                            /* changed */

  // Output
  y = 26350.0f * x1;                                           /* changed: 26350.0f */
  // State Equation
  x1_dot = -tau * x1 + tau * delta_th_c;
  // Update State
  x1 += dt_dx * x1_dot;

  return y;
}


/* Elevator */
REAL_TYPE
elevator( REAL_TYPE delta_e_c )
{

  static REAL_TYPE y  = delta_e_eq;
  static REAL_TYPE x1 = delta_e_eq;
  static REAL_TYPE x2 = 0.0;
  static REAL_TYPE x1_dot = 0.0;
  static REAL_TYPE x2_dot = 0.0;
  static REAL_TYPE omega = 25.0;
  static REAL_TYPE xi = 0.85;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; y = x1 = delta_e_eq; x2 = x1_dot = x2_dot = 0.0; /* changed */
  }                                                            /* changed */

  // Output
  y = x1;
  // State Equation
  x1_dot = x2;
  x2_dot = -omega * omega * x1 - 2.0f * xi * omega * x2        /* changed: 2.0f */
           + omega * omega * delta_e_c;
  // Update State
  x1 += dt_de * x1_dot;
  x2 += dt_de * x2_dot;

  return y;
}


/* Flight dynamics */
void aircraft_dynamics ( REAL_TYPE delta_e, REAL_TYPE T,
                         struct aircraft_dynamics_outs_t *outputs )
{

  static int debut = 1;

  static REAL_TYPE u  = 0.0;
  static REAL_TYPE w  = 0.0;
  static REAL_TYPE q  = 0.0;
  static REAL_TYPE theta  = 0.0;
  static REAL_TYPE h  = 0.0;
  static REAL_TYPE u_dot  = 0.0;
  static REAL_TYPE w_dot  = 0.0;
  static REAL_TYPE q_dot  = 0.0;
  static REAL_TYPE theta_dot = 0.0;
  static REAL_TYPE h_dot  = 0.0;

  static REAL_TYPE CD   = 0.0;
  static REAL_TYPE CL   = 0.0;
  static REAL_TYPE Cm   = 0.0;

  static REAL_TYPE Xa   = 0.0;
  static REAL_TYPE Za   = 0.0;
  static REAL_TYPE Ma   = 0.0;

  static REAL_TYPE alpha  = 0.0;
  static REAL_TYPE qbar   = 0.0;
  static REAL_TYPE V  = 0.0;
  static REAL_TYPE rho  = 0.0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; debut = 1;                               /* changed */
    u = w = q = theta = h = 0.0;                               /* changed */
    u_dot = w_dot = q_dot = theta_dot = h_dot = 0.0;           /* changed */
    CD = CL = Cm = Xa = Za = Ma = alpha = qbar = V = rho = 0.0; /* changed */
  }                                                            /* changed */

  if ( debut ) {
    debut = 0;
    rosace_arg( theta_eq );                                    /* changed: diagnostic */
    u     = Va_eq * MATH_COS( theta_eq );
    w     = Va_eq * MATH_SIN( theta_eq );
    q     = 0.0;
    theta = theta_eq;
    h     = h_eq;
  }

  rho   = rho0 * pow( 1.0f + T0_h / T0_0 * h, - g0 / ( Rs * T0_h ) - 1.0f ); /* changed: 1.0f */
  alpha = atan( w / u );
  rosace_arg( alpha );                                         /* changed: diagnostic */
  rosace_arg( theta );                                         /* changed: diagnostic */
  V     = sqrt( u * u + w * w );
  qbar  = 0.5f * rho * V * V;                                  /* changed: 0.5f */
  CL    = CL_deltae * delta_e + CL_alpha * ( alpha - alpha_0 );
  CD    = CD_0 + CD_deltae * delta_e
          + CD_alpha * ( alpha - alpha_0 ) * ( alpha - alpha_0 );
  Cm    = Cm_0 + Cm_deltae * delta_e
          + Cm_alpha * alpha + 0.5f * Cm_q * q * cbar / V;     /* changed: 0.5f */
  Xa    = - qbar * S * ( CD * MATH_COS( alpha ) - CL * MATH_SIN( alpha ) );
  Za    = - qbar * S * ( CD * MATH_SIN( alpha ) + CL * MATH_COS( alpha ) );
  Ma    = qbar * cbar * S * Cm;

  // Output
  outputs -> Va = V;
  outputs -> Vz = w * MATH_COS( theta ) - u * MATH_SIN( theta );
  outputs -> q  = q;
  outputs -> az = g0 * MATH_COS( theta ) + Za / masse;
  outputs -> h  = h;
  // State Equation
  u_dot     = - g0 * sin ( theta ) - q * w + ( Xa + T ) / masse;
  w_dot     = g0 * MATH_COS ( theta ) + q * u + Za / masse;
  q_dot     = Ma / I_y;
  theta_dot = q;
  h_dot     = u * MATH_SIN( theta ) - w * MATH_COS( theta );
  // Update State
  u     += dt * u_dot;
  w     += dt * w_dot;
  q     += dt * q_dot;
  theta += dt * theta_dot;
  h     += dt * h_dot;

  /* changed: the dead static Time (Time = Time + dt) is dropped */
}


/*
   The commanded altitude
*/
REAL_TYPE input_h_c( void )
{
  return h_c;
}


/*
   The commanded airspeed
*/
REAL_TYPE input_Va_c( void )
{
  return Va_c;
}


void output_delta_th_c( REAL_TYPE delta_th_c )
{
  rosace_fold( delta_th_c );                                   /* changed */
}


void output_delta_e_c( REAL_TYPE delta_e_c )
{
  rosace_fold( delta_e_c );                                    /* changed */
}

/* ------------------------------------------------------------------------
   io.c
   ------------------------------------------------------------------------ */

void ROSACE_update_altitude_command( REAL_TYPE h_cons )
{
  h_c = h_cons;
}

void ROSACE_write_outputs( output_t *v )
{

}

/* ------------------------------------------------------------------------
   assemblage.c
   ------------------------------------------------------------------------ */

// Definition of true and false here instead of using stdbool.h
#define true 1
#define false  0

/* changed: double -> float in this block */
float aircraft_dynamics495_Va_Va_filter_100449_Va[ 2 ];
float Vz_control_50483_delta_e_c_elevator489_delta_e_c;
float Va_filter_100449_Va_f_Va_control_50474_Va_f[ 2 ];
float Vz_filter_100452_Vz_f_Va_control_50474_Vz_f[ 2 ];
float q_filter_100455_q_f_Va_control_50474_q_f[ 2 ];
float Va_c_Va_control_50474_Va_c;
float h_filter_100446_h_f_altitude_hold_50464_h_f[ 2 ];
float h_c_altitude_hold_50464_h_c;
float Va_control_50474_delta_th_c_delta_th_c;
float aircraft_dynamics495_az_az_filter_100458_az[ 2 ];
float aircraft_dynamics495_Vz_Vz_filter_100452_Vz[ 2 ];
float aircraft_dynamics495_q_q_filter_100455_q[ 2 ];
float elevator489_delta_e_aircraft_dynamics495_delta_e[ 3 ] = {0.0120096156525, 0.0120096156525, 0.0120096156525};
float engine486_T_aircraft_dynamics495_T[ 3 ] = {41813.9211946, 41813.9211946, 41813.9211946};
float aircraft_dynamics495_h_h_filter_100446_h[ 2 ];
float Va_control_50474_delta_th_c_engine486_delta_th_c;
float Vz_filter_100452_Vz_f_Vz_control_50483_Vz_f[ 2 ];
float altitude_hold_50464_Vz_c_Vz_control_50483_Vz_c;
float q_filter_100455_q_f_Vz_control_50483_q_f[ 2 ];
float az_filter_100458_az_f_Vz_control_50483_az_f[ 2 ];
float Vz_control_50483_delta_e_c_delta_e_c;

/* changed: the globals above (and the commands) back to their initial values */
static void rosace_reset_globals( void )
{
  for ( int i = 0; i < 2; i++ ) {
    aircraft_dynamics495_Va_Va_filter_100449_Va[ i ] = 0;
    Va_filter_100449_Va_f_Va_control_50474_Va_f[ i ] = 0;
    Vz_filter_100452_Vz_f_Va_control_50474_Vz_f[ i ] = 0;
    q_filter_100455_q_f_Va_control_50474_q_f[ i ] = 0;
    h_filter_100446_h_f_altitude_hold_50464_h_f[ i ] = 0;
    aircraft_dynamics495_az_az_filter_100458_az[ i ] = 0;
    aircraft_dynamics495_Vz_Vz_filter_100452_Vz[ i ] = 0;
    aircraft_dynamics495_q_q_filter_100455_q[ i ] = 0;
    aircraft_dynamics495_h_h_filter_100446_h[ i ] = 0;
    Vz_filter_100452_Vz_f_Vz_control_50483_Vz_f[ i ] = 0;
    q_filter_100455_q_f_Vz_control_50483_q_f[ i ] = 0;
    az_filter_100458_az_f_Vz_control_50483_az_f[ i ] = 0;
  }
  for ( int i = 0; i < 3; i++ ) {
    elevator489_delta_e_aircraft_dynamics495_delta_e[ i ] = 0.0120096156525;
    engine486_T_aircraft_dynamics495_T[ i ] = 41813.9211946;
  }
  Vz_control_50483_delta_e_c_elevator489_delta_e_c = 0;
  Va_c_Va_control_50474_Va_c = 0;
  h_c_altitude_hold_50464_h_c = 0;
  Va_control_50474_delta_th_c_delta_th_c = 0;
  Va_control_50474_delta_th_c_engine486_delta_th_c = 0;
  altitude_hold_50464_Vz_c_Vz_control_50483_Vz_c = 0;
  Vz_control_50483_delta_e_c_delta_e_c = 0;
  Vz_c = -2.5;
  Va_c = 0.0;
  h_c = 10000;
}

int Va_filter_100449_fun( void *args )
{
  float Va_f;                                                  /* changed: float */
  static int Va_rcell = 0;
  const struct write_proto_t Va_f_Va_control_50474_Va_f_write =
  { NULL, 0, ( int [] ){ true, false }, 2 };
  static int Va_f_Va_control_50474_Va_f_wcell = 0;
  static int instance = 0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; Va_rcell = Va_f_Va_control_50474_Va_f_wcell = instance = 0; /* changed */
  }                                                            /* changed */

  Va_f = Va_filter_100( aircraft_dynamics495_Va_Va_filter_100449_Va[ Va_rcell ] );
  Va_rcell = ( Va_rcell + 1 ) % 2;
  if ( must_write( Va_f_Va_control_50474_Va_f_write, instance ) ) {
    Va_filter_100449_Va_f_Va_control_50474_Va_f[ Va_f_Va_control_50474_Va_f_wcell ] =
      Va_f;
    Va_f_Va_control_50474_Va_f_wcell = ( Va_f_Va_control_50474_Va_f_wcell + 1 ) % 2;
  }
  instance++;

  return 0;
}

int elevator489_fun( void *args )
{
  float delta_e;                                               /* changed: float */
  static int delta_e_aircraft_dynamics495_delta_e_wcell = 1;
  static int instance = 0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; delta_e_aircraft_dynamics495_delta_e_wcell = 1; instance = 0; /* changed */
  }                                                            /* changed */

  delta_e = elevator( Vz_control_50483_delta_e_c_elevator489_delta_e_c );
  elevator489_delta_e_aircraft_dynamics495_delta_e[ delta_e_aircraft_dynamics495_delta_e_wcell ]
    = delta_e;
  delta_e_aircraft_dynamics495_delta_e_wcell =
    ( delta_e_aircraft_dynamics495_delta_e_wcell + 1 ) % 3;
  instance++;

  return 0;
}

int Va_control_50474_fun( void *args )
{
  float delta_th_c;                                            /* changed: float */
  static int Va_f_rcell = 0;
  static int Vz_f_rcell = 0;
  static int q_f_rcell = 0;
  static int instance = 0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; Va_f_rcell = Vz_f_rcell = q_f_rcell = instance = 0; /* changed */
  }                                                            /* changed */

  delta_th_c = Va_control_50(
                 Va_filter_100449_Va_f_Va_control_50474_Va_f[ Va_f_rcell ],
                 Vz_filter_100452_Vz_f_Va_control_50474_Vz_f[ Vz_f_rcell ],
                 q_filter_100455_q_f_Va_control_50474_q_f[ q_f_rcell ],
                 Va_c_Va_control_50474_Va_c );
  Va_f_rcell = ( Va_f_rcell + 1 ) % 2;
  Vz_f_rcell = ( Vz_f_rcell + 1 ) % 2;
  q_f_rcell = ( q_f_rcell + 1 ) % 2;
  Va_control_50474_delta_th_c_engine486_delta_th_c = delta_th_c;
  Va_control_50474_delta_th_c_delta_th_c = delta_th_c;
  instance++;

  return 0;
}

int Va_c0_fun( void *args )
{
  float Va_c;                                                  /* changed: float */
  static int instance = 0;

  Va_c = input_Va_c();
  Va_c_Va_control_50474_Va_c = Va_c;
  instance++;

  return 0;
}

int altitude_hold_50464_fun( void *args )
{
  float Vz_c;                                                  /* changed: float */
  static int h_f_rcell = 0;
  static int instance = 0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; h_f_rcell = instance = 0;                /* changed */
  }                                                            /* changed */

  Vz_c = altitude_hold_50( h_filter_100446_h_f_altitude_hold_50464_h_f[ h_f_rcell ],
                           h_c_altitude_hold_50464_h_c );
  h_f_rcell = ( h_f_rcell + 1 ) % 2;
  altitude_hold_50464_Vz_c_Vz_control_50483_Vz_c = Vz_c;
  instance++;

  return 0;
}

int delta_th_c0_fun( void *args )
{
  static int instance = 0;

  output_delta_th_c( Va_control_50474_delta_th_c_delta_th_c );
  instance++;

  return 0;
}

int az_filter_100458_fun( void *args )
{
  float az_f;                                                  /* changed: float */
  static int az_rcell = 0;
  const struct write_proto_t az_f_Vz_control_50483_az_f_write =
  { NULL, 0, ( int [] ){ true, false }, 2 };
  static int az_f_Vz_control_50483_az_f_wcell = 0;
  static int instance = 0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; az_rcell = az_f_Vz_control_50483_az_f_wcell = instance = 0; /* changed */
  }                                                            /* changed */

  az_f = az_filter_100( aircraft_dynamics495_az_az_filter_100458_az[ az_rcell ] );
  az_rcell = ( az_rcell + 1 ) % 2;
  if ( must_write( az_f_Vz_control_50483_az_f_write, instance ) ) {
    az_filter_100458_az_f_Vz_control_50483_az_f[ az_f_Vz_control_50483_az_f_wcell ] =
      az_f;
    az_f_Vz_control_50483_az_f_wcell = ( az_f_Vz_control_50483_az_f_wcell + 1 ) % 2;
  }
  instance++;

  return 0;
}

int Vz_filter_100452_fun( void *args )
{
  float Vz_f;                                                  /* changed: float */
  static int Vz_rcell = 0;
  const struct write_proto_t Vz_f_Va_control_50474_Vz_f_write =
  { NULL, 0, ( int [] ){ true, false }, 2 };
  static int Vz_f_Va_control_50474_Vz_f_wcell = 0;
  const struct write_proto_t Vz_f_Vz_control_50483_Vz_f_write =
  { NULL, 0, ( int [] ){ true, false }, 2 };
  static int Vz_f_Vz_control_50483_Vz_f_wcell = 0;
  static int instance = 0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; Vz_rcell = Vz_f_Va_control_50474_Vz_f_wcell = 0; /* changed */
    Vz_f_Vz_control_50483_Vz_f_wcell = instance = 0;           /* changed */
  }                                                            /* changed */

  Vz_f = Vz_filter_100( aircraft_dynamics495_Vz_Vz_filter_100452_Vz[ Vz_rcell ] );
  Vz_rcell = ( Vz_rcell + 1 ) % 2;
  if ( must_write( Vz_f_Va_control_50474_Vz_f_write, instance ) ) {
    Vz_filter_100452_Vz_f_Va_control_50474_Vz_f[ Vz_f_Va_control_50474_Vz_f_wcell ] =
      Vz_f;
    Vz_f_Va_control_50474_Vz_f_wcell = ( Vz_f_Va_control_50474_Vz_f_wcell + 1 ) % 2;
  }
  if ( must_write( Vz_f_Vz_control_50483_Vz_f_write, instance ) ) {
    Vz_filter_100452_Vz_f_Vz_control_50483_Vz_f[ Vz_f_Vz_control_50483_Vz_f_wcell ] =
      Vz_f;
    Vz_f_Vz_control_50483_Vz_f_wcell = ( Vz_f_Vz_control_50483_Vz_f_wcell + 1 ) % 2;
  }
  instance++;

  return 0;
}

int q_filter_100455_fun( void *args )
{
  float q_f;                                                   /* changed: float */
  static int q_rcell = 0;
  const struct write_proto_t q_f_Va_control_50474_q_f_write =
  { NULL, 0, ( int [] ){ true, false }, 2 };
  static int q_f_Va_control_50474_q_f_wcell = 0;
  const struct write_proto_t q_f_Vz_control_50483_q_f_write =
  { NULL, 0, ( int [] ){ true, false }, 2 };
  static int q_f_Vz_control_50483_q_f_wcell = 0;
  static int instance = 0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; q_rcell = q_f_Va_control_50474_q_f_wcell = 0; /* changed */
    q_f_Vz_control_50483_q_f_wcell = instance = 0;             /* changed */
  }                                                            /* changed */

  q_f = q_filter_100( aircraft_dynamics495_q_q_filter_100455_q[ q_rcell ] );
  q_rcell = ( q_rcell + 1 ) % 2;
  if ( must_write( q_f_Va_control_50474_q_f_write, instance ) ) {
    q_filter_100455_q_f_Va_control_50474_q_f[ q_f_Va_control_50474_q_f_wcell ] = q_f;
    q_f_Va_control_50474_q_f_wcell = ( q_f_Va_control_50474_q_f_wcell + 1 ) % 2;
  }
  if ( must_write( q_f_Vz_control_50483_q_f_write, instance ) ) {
    q_filter_100455_q_f_Vz_control_50483_q_f[ q_f_Vz_control_50483_q_f_wcell ] = q_f;
    q_f_Vz_control_50483_q_f_wcell = ( q_f_Vz_control_50483_q_f_wcell + 1 ) % 2;
  }
  instance++;

  return 0;
}

int aircraft_dynamics495_fun( void *args )
{
  struct aircraft_dynamics_outs_t aircraft_dynamics495_fun_outs;
  static int delta_e_rcell = 0;
  static int T_rcell = 0;
  const struct write_proto_t Va_Va_filter_100449_Va_write =
  { NULL, 0, ( int [] ){ true, false }, 2 };
  static int Va_Va_filter_100449_Va_wcell = 0;
  const struct write_proto_t Vz_Vz_filter_100452_Vz_write =
  { NULL, 0, ( int [] ){ true, false }, 2 };
  static int Vz_Vz_filter_100452_Vz_wcell = 0;
  const struct write_proto_t q_q_filter_100455_q_write =
  { NULL, 0, ( int [] ){ true, false }, 2 };
  static int q_q_filter_100455_q_wcell = 0;
  const struct write_proto_t az_az_filter_100458_az_write =
  { NULL, 0, ( int [] ){ true, false }, 2 };
  static int az_az_filter_100458_az_wcell = 0;
  const struct write_proto_t h_h_filter_100446_h_write =
  { NULL, 0, ( int [] ){ true, false }, 2 };
  static int h_h_filter_100446_h_wcell = 0;
  static int instance = 0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; delta_e_rcell = T_rcell = 0;             /* changed */
    Va_Va_filter_100449_Va_wcell = Vz_Vz_filter_100452_Vz_wcell = 0; /* changed */
    q_q_filter_100455_q_wcell = az_az_filter_100458_az_wcell = 0; /* changed */
    h_h_filter_100446_h_wcell = instance = 0;                  /* changed */
  }                                                            /* changed */

  aircraft_dynamics(
    elevator489_delta_e_aircraft_dynamics495_delta_e[ delta_e_rcell ],
    engine486_T_aircraft_dynamics495_T[ T_rcell ], &aircraft_dynamics495_fun_outs );
  delta_e_rcell = ( delta_e_rcell + 1 ) % 3;
  T_rcell = ( T_rcell + 1 ) % 3;
  if ( must_write( Va_Va_filter_100449_Va_write, instance ) ) {
    aircraft_dynamics495_Va_Va_filter_100449_Va[ Va_Va_filter_100449_Va_wcell ] =
      aircraft_dynamics495_fun_outs.Va;
    Va_Va_filter_100449_Va_wcell = ( Va_Va_filter_100449_Va_wcell + 1 ) % 2;
  }
  if ( must_write( Vz_Vz_filter_100452_Vz_write, instance ) ) {
    aircraft_dynamics495_Vz_Vz_filter_100452_Vz[ Vz_Vz_filter_100452_Vz_wcell ] =
      aircraft_dynamics495_fun_outs.Vz;
    Vz_Vz_filter_100452_Vz_wcell = ( Vz_Vz_filter_100452_Vz_wcell + 1 ) % 2;
  }
  if ( must_write( q_q_filter_100455_q_write, instance ) ) {
    aircraft_dynamics495_q_q_filter_100455_q[ q_q_filter_100455_q_wcell ] =
      aircraft_dynamics495_fun_outs.q;
    q_q_filter_100455_q_wcell = ( q_q_filter_100455_q_wcell + 1 ) % 2;
  }
  if ( must_write( az_az_filter_100458_az_write, instance ) ) {
    aircraft_dynamics495_az_az_filter_100458_az[ az_az_filter_100458_az_wcell ] =
      aircraft_dynamics495_fun_outs.az;
    az_az_filter_100458_az_wcell = ( az_az_filter_100458_az_wcell + 1 ) % 2;
  }
  if ( must_write( h_h_filter_100446_h_write, instance ) ) {
    aircraft_dynamics495_h_h_filter_100446_h[ h_h_filter_100446_h_wcell ] =
      aircraft_dynamics495_fun_outs.h;
    h_h_filter_100446_h_wcell = ( h_h_filter_100446_h_wcell + 1 ) % 2;
  }
  instance++;

  return 0;
}

int h_filter_100446_fun( void *args )
{
  float h_f;                                                   /* changed: float */
  static int h_rcell = 0;
  const struct write_proto_t h_f_altitude_hold_50464_h_f_write =
  { NULL, 0, ( int [] ){ true, false }, 2 };
  static int h_f_altitude_hold_50464_h_f_wcell = 0;
  static int instance = 0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; h_rcell = h_f_altitude_hold_50464_h_f_wcell = instance = 0; /* changed */
  }                                                            /* changed */

  h_f = h_filter_100( aircraft_dynamics495_h_h_filter_100446_h[ h_rcell ] );
  h_rcell = ( h_rcell + 1 ) % 2;
  if ( must_write( h_f_altitude_hold_50464_h_f_write, instance ) ) {
    h_filter_100446_h_f_altitude_hold_50464_h_f[ h_f_altitude_hold_50464_h_f_wcell ] =
      h_f;
    h_f_altitude_hold_50464_h_f_wcell = ( h_f_altitude_hold_50464_h_f_wcell + 1 ) %
                                        2;
  }
  instance++;

  return 0;
}

int engine486_fun( void *args )
{
  float T;                                                     /* changed: float */
  static int T_aircraft_dynamics495_T_wcell = 1;
  static int instance = 0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; T_aircraft_dynamics495_T_wcell = 1; instance = 0; /* changed */
  }                                                            /* changed */

  T = engine( Va_control_50474_delta_th_c_engine486_delta_th_c );
  engine486_T_aircraft_dynamics495_T[ T_aircraft_dynamics495_T_wcell ] = T;
  T_aircraft_dynamics495_T_wcell = ( T_aircraft_dynamics495_T_wcell + 1 ) % 3;
  instance++;

  return 0;
}

int Vz_control_50483_fun( void *args )
{
  float delta_e_c;                                             /* changed: float */
  static int Vz_f_rcell = 0;
  static int q_f_rcell = 0;
  static int az_f_rcell = 0;
  static int instance = 0;
  static int gen = -1;                                         /* changed */
  if ( gen != rosace_gen ) {                                   /* changed */
    gen = rosace_gen; Vz_f_rcell = q_f_rcell = az_f_rcell = instance = 0; /* changed */
  }                                                            /* changed */

  delta_e_c = Vz_control_50(
                Vz_filter_100452_Vz_f_Vz_control_50483_Vz_f[ Vz_f_rcell ],
                altitude_hold_50464_Vz_c_Vz_control_50483_Vz_c,
                q_filter_100455_q_f_Vz_control_50483_q_f[ q_f_rcell ],
                az_filter_100458_az_f_Vz_control_50483_az_f[ az_f_rcell ] );
  Vz_f_rcell = ( Vz_f_rcell + 1 ) % 2;
  q_f_rcell = ( q_f_rcell + 1 ) % 2;
  az_f_rcell = ( az_f_rcell + 1 ) % 2;
  Vz_control_50483_delta_e_c_delta_e_c = delta_e_c;
  Vz_control_50483_delta_e_c_elevator489_delta_e_c = delta_e_c;
  instance++;

  return 0;
}

int delta_e_c0_fun( void *args )
{
  static int instance = 0;

  output_delta_e_c( Vz_control_50483_delta_e_c_delta_e_c );
  instance++;

  return 0;
}

int h_c0_fun( void *args )
{
  float h_c;                                                   /* changed: float */
  static int instance = 0;

  h_c = input_h_c();
  h_c_altitude_hold_50464_h_c = h_c;
  instance++;

  return 0;
}

#define PLUD_TASK_NUMBER 15
static struct nonencoded_task_params static_task_set[ PLUD_TASK_NUMBER ] = {
  { "h_c0", 1000, 0, 1, 1000, h_c0_fun },
  { "delta_e_c0", 200, 0, 1, 200, delta_e_c0_fun },
  { "Vz_control_50483", 200, 0, 1, 200, Vz_control_50483_fun },
  { "engine486", 50, 0, 1, 50, engine486_fun },
  { "h_filter_100446", 100, 0, 1, 100, h_filter_100446_fun },
  { "aircraft_dynamics495", 50, 0, 1, 50, aircraft_dynamics495_fun },
  { "q_filter_100455", 100, 0, 1, 100, q_filter_100455_fun },
  { "Vz_filter_100452", 100, 0, 1, 100, Vz_filter_100452_fun },
  { "az_filter_100458", 100, 0, 1, 100, az_filter_100458_fun },
  { "delta_th_c0", 200, 0, 1, 200, delta_th_c0_fun },
  { "altitude_hold_50464", 200, 0, 1, 200, altitude_hold_50464_fun },
  { "Va_c0", 1000, 0, 1, 1000, Va_c0_fun },
  { "Va_control_50474", 200, 0, 1, 200, Va_control_50474_fun },
  { "elevator489", 50, 0, 1, 50, elevator489_fun },
  { "Va_filter_100449", 100, 0, 1, 100, Va_filter_100449_fun }
};

void get_task_set ( int *task_number, struct nonencoded_task_params **task_set )
{
  *task_number = PLUD_TASK_NUMBER;
  *task_set = static_task_set;
}

/* ------------------------------------------------------------------------
   common.c
   ------------------------------------------------------------------------ */

void rosace_init( void )
{

  // Initial values
  outs.sig_outputs.Va = 0;
  outs.sig_outputs.Vz = 0;
  outs.sig_outputs.q  = 0;
  outs.sig_outputs.az = 0;
  outs.sig_outputs.h  = 0;
  outs.t_simu         = 0;
  step_simu           = 0;

  // Get the task set (required for CALL() macro)
  int tmp;
  get_task_set( &tmp, &tasks );
}


void copy_output_vars( output_t *v, uint64_t step )
{
  v->sig_outputs.Va   = aircraft_dynamics495_Va_Va_filter_100449_Va[ step % 2 ];
  v->sig_outputs.Vz   = aircraft_dynamics495_Vz_Vz_filter_100452_Vz[ step % 2 ];
  v->sig_outputs.q    = aircraft_dynamics495_q_q_filter_100455_q[ step % 2 ];
  v->sig_outputs.az   = aircraft_dynamics495_az_az_filter_100458_az[ step % 2 ];
  v->sig_outputs.h    = aircraft_dynamics495_h_h_filter_100446_h[ step % 2 ];
  v->sig_delta_th_c = Va_control_50474_delta_th_c_delta_th_c;
  v->sig_delta_e_c  = Vz_control_50483_delta_e_c_delta_e_c;
}

/* ------------------------------------------------------------------------
   ros_th1.c .. ros_th5.c: the threads' loops
   ------------------------------------------------------------------------ */

void* ros_th1_thread1( void* arg ) {
  uint64_t mystep_simu = step_simu;

  _Pragma( "loopbound min 60000 max 60000" )
  while( step_simu<max_step_simu ) {
    // --- 200 Hz ---
    CALL( ENGINE );
    // --- End 200 Hz ---

    // --- 100 Hz ---
    if( mystep_simu%2 == 0 ) {
      CALL( VZ_FILTER );
    }
    // --- End 100 Hz ---

    // --- 10 Hz ---
    if( mystep_simu%20 == 0 )
      CALL( VA_C0 );
    // --- End 10 Hz ---

    // --- 50 Hz ---
    if( mystep_simu%4 == 0 ) {
      CALL( VA_CONTROL );
    }
    if( mystep_simu%4 == 3 ) {
      CALL( DELTA_TH_C0 );
    }
    // --- End 50 Hz ---

    step_simu    = step_simu + 1;
    outs.t_simu += 5;

    // Print output
    copy_output_vars( &outs, step_simu );
    if ( step_simu%10 )
      ROSACE_write_outputs( &outs );

    mystep_simu++;
  }
  return NULL;
}

void* ros_th2_thread2( void* arg ) {
  uint64_t mystep_simu = step_simu;

  _Pragma( "loopbound min 60000 max 60000" )
  while( mystep_simu<max_step_simu ) {           //step_simu zu mystep_simu geändert
    // --- 200 Hz ---
    CALL( ELEVATOR );
    CALL( AIRCRAFT_DYN );
    // --- End 200 Hz ---

    // --- 100 Hz ---
    if( mystep_simu%2 == 0 ) {
      CALL(H_FILTER);
    }
    // --- End 100 Hz ---

    // --- 10 Hz ---
    if( mystep_simu%20 == 0 )
      CALL(H_C0);
    // --- End 10 Hz ---

    // --- 50 Hz ---
    if( mystep_simu%4 == 0 ) {
      CALL(ALTI_HOLD);
      CALL(VZ_CONTROL);
    }

    if( mystep_simu%4 == 3 ) {
      CALL(DELTA_E_C0);
    }
    // --- End 50 Hz ---

    mystep_simu++;
  }
  return NULL;
}

void* ros_th3_thread3( void* arg ) {
  uint64_t mystep_simu = step_simu;

  _Pragma( "loopbound min 60000 max 60000" )
  while( mystep_simu<max_step_simu ) {
    // --- 100 Hz ---
    if( mystep_simu%2 == 0 ) {
      CALL(Q_FILTER);
    }
    // --- End 100 Hz ---
    mystep_simu++;
  }
  return NULL;
}

void* ros_th4_thread4( void* arg ) {
  uint64_t mystep_simu = step_simu;

  _Pragma( "loopbound min 60000 max 60000" )
  while( mystep_simu < max_step_simu ) {
    // --- 100 Hz ---
    if( mystep_simu % 2 == 0 ) {
      CALL( VA_FILTER );
    }
    // --- End 100 Hz ---
    mystep_simu++;
  }
  return NULL;
}

void* ros_th5_thread5( void* arg ) {
  uint64_t mystep_simu = step_simu;

  _Pragma( "loopbound min 60000 max 60000" )
  while( mystep_simu < max_step_simu ) {
  // --- 100 Hz ---
    if( mystep_simu % 2 == 0 ) {
      CALL( AZ_FILTER );
    }
    // --- End 100 Hz ---
    mystep_simu++;
  }
  return NULL;
}

/* ------------------------------------------------------------------------
   main (changed: written for this driver)
   ------------------------------------------------------------------------ */

static void fold_buf( const float *b, int n )
{
  for ( int i = 0; i < n; i++ )
    rosace_fold( b[ i ] );
}

/* what thread `th` hands to the other threads, at the end of a run */
static void fold_state( int th )
{
  switch ( th ) {
    case 1:
      fold_buf( engine486_T_aircraft_dynamics495_T, 3 );
      fold_buf( Vz_filter_100452_Vz_f_Va_control_50474_Vz_f, 2 );
      fold_buf( Vz_filter_100452_Vz_f_Vz_control_50483_Vz_f, 2 );
      rosace_fold( outs.sig_outputs.Va );
      rosace_fold( outs.sig_outputs.Vz );
      rosace_fold( outs.sig_outputs.q );
      rosace_fold( outs.sig_outputs.az );
      rosace_fold( outs.sig_outputs.h );
      rosace_fold( outs.sig_delta_th_c );
      rosace_fold( outs.sig_delta_e_c );
      rosace_hash = rosace_hash * 31u + ( unsigned ) outs.t_simu;
      break;
    case 2:
      fold_buf( elevator489_delta_e_aircraft_dynamics495_delta_e, 3 );
      fold_buf( aircraft_dynamics495_Va_Va_filter_100449_Va, 2 );
      fold_buf( aircraft_dynamics495_Vz_Vz_filter_100452_Vz, 2 );
      fold_buf( aircraft_dynamics495_q_q_filter_100455_q, 2 );
      fold_buf( aircraft_dynamics495_az_az_filter_100458_az, 2 );
      fold_buf( aircraft_dynamics495_h_h_filter_100446_h, 2 );
      fold_buf( h_filter_100446_h_f_altitude_hold_50464_h_f, 2 );
      break;
    case 3:
      fold_buf( q_filter_100455_q_f_Va_control_50474_q_f, 2 );
      fold_buf( q_filter_100455_q_f_Vz_control_50483_q_f, 2 );
      break;
    case 4:
      fold_buf( Va_filter_100449_Va_f_Va_control_50474_Va_f, 2 );
      break;
    case 5:
      fold_buf( az_filter_100458_az_f_Vz_control_50483_az_f, 2 );
      break;
  }
}

int main( int argc, char **argv )
{
  int th = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  int runs = argc > 2 ? atoi( argv[ 2 ] ) : 1;
  for ( int k = 0; k < runs; k ++ ) {
    rosace_gen = k + 1;
    rosace_reset_globals();
    /* ros_thN_init */
    rosace_init();
    /* ros_thN_main: ros_thN_run_rosace( 300*200 ) */
    max_step_simu = 300 * 200;
    if ( th == 1 )
      Va_c = 0.25f * ( float ) k;
    ROSACE_update_altitude_command( 11000.0f - 0.5f * ( float ) ( k % 13 ) );
    switch ( th ) {
      case 1: ros_th1_thread1( NULL ); break;
      case 2: ros_th2_thread2( NULL ); break;
      case 3: ros_th3_thread3( NULL ); break;
      case 4: ros_th4_thread4( NULL ); break;
      case 5: ros_th5_thread5( NULL ); break;
    }
    fold_state( th );
  }
  printf( "runs %d hash %u\n", runs, rosace_hash );
  if ( th == 2 )
    fprintf( stderr, "largest |sinf/cosf argument|: %g (the large-argument path"
             " starts above 201.06)\n", rosace_maxarg );
  return 0;
}
