$PROB One-compartment model with first-order absorption (translated from run1.ctl)
$PARAM KA = 1.1, CL = 3.2, V = 28.5
$CMT GUT CENT
$MAIN
double KAi = KA * exp(EKA);
double CLi = CL * exp(ECL);
double Vi  = V  * exp(EV);
$OMEGA @labels EKA ECL EV
0.12 0.08 0.05
$SIGMA @labels PROP
0.018
$ODE
dxdt_GUT  = -KAi * GUT;
dxdt_CENT =  KAi * GUT - CLi / Vi * CENT;
$TABLE
double IPRED = CENT / Vi;
double DV = IPRED * (1 + PROP);
$CAPTURE IPRED DV
