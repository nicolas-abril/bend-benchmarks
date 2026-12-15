(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's almabench/almabench.ml (OCamlPro/operf-micro @ 037f56c493):
   its code is copied below with every float literal read as a float32
   ((of_string "..."), negated ones with -.) and the convergence test of
   Kepler's equation changed from 1e-12 to 1e-6; result_1, the check and the
   registration are left out, and a driver added.
   Licence: MIT (LICENSES/operf-micro-MIT); ALMABENCH is public domain.
   Build, beside ../f32.ml:
     ocamlfind ocamlopt -I .. ../f32.ml almabench_f32.ml -o almabench_f32
   Its output, with no arguments, is operf-micro/almabench/expected.txt.

   changed for nicolas-abril/bend-benchmarks: every float operation in single
   precision (open F32, see ../f32.ml), as the Bend port computes in F32. In
   F32, Kepler's iteration reaches a fixed point where dae is about 1e-7 or
   1e-8 (ae + dae rounds back to ae), so |dae| < 1e-12 never holds and the
   loop would not end; with 1e-6 it runs 10 times at every planet and day
   run here, as the double version (almabench.ml) does at every day of
   2000-2099 (counted). The driver computes DAYS = 250,000 days (times the
   number of command-line words) from J2000 + 1 and prints the first day's
   right ascensions and declinations and the sums over every day and planet
   of the right ascensions, the declinations and the components of the
   velocity (planetpv computes it; radecdist reads only the position). *)

open F32
let pic = (of_string "3.14159265358979323846")
and j2000     = (of_string "2451545.0")
and jcentury  = (of_string "36525.0")
and jmillenia = (of_string "365250.0")

let twopi     = (of_string "2.0") *. pic
and a2r       = pic /. (of_string "648000.0")
and r2h       = (of_string "12.0") /. pic
and r2d       = (of_string "180.0") /. pic
and gaussk    = (of_string "0.01720209895")

(* number of days to include in test *)
(* let test_loops  = 5  (\* was: 20 *\) *)
(* and test_length = 36525 *)

(* sin and cos of j2000 mean obliquity (iau 1976) *)
and sineps = (of_string "0.3977771559319137")
and coseps = (of_string "0.9174820620691818")

and amas = [|  (of_string "6023600.0"); (of_string "408523.5"); (of_string "328900.5"); (of_string "3098710.0"); (of_string "1047.355"); (of_string "3498.5"); (of_string "22869.0"); (of_string "19314.0") |]

(*
 * tables giving the mean keplerian elements, limited to t**2 terms:
 *        a       semi-major axis (au)
 *        dlm     mean longitude (degree and arcsecond)
 *        e       eccentricity
 *        pi      longitude of the perihelion (degree and arcsecond)
 *        dinc    inclination (degree and arcsecond)
 *        omega   longitude of the ascending node (degree and arcsecond)
 *)
and a = [|
  [|   (of_string "0.3870983098");             (of_string "0.0");        (of_string "0.0") |];
  [|   (of_string "0.7233298200");             (of_string "0.0");        (of_string "0.0") |];
  [|   (of_string "1.0000010178");             (of_string "0.0");        (of_string "0.0") |];
  [|   (of_string "1.5236793419");         (of_string "3e-10");        (of_string "0.0") |];
  [|   (of_string "5.2026032092");     (of_string "19132e-10");  -.(of_string "39e-10") |];
  [|   (of_string "9.5549091915"); -.(of_string "0.0000213896");  (of_string "444e-10") |];
  [|  (of_string "19.2184460618");     -.(of_string "3716e-10");  (of_string "979e-10") |];
  [|  (of_string "30.1103868694");    -.(of_string "16635e-10");  (of_string "686e-10") |] |]

and dlm =
  [| [| (of_string "252.25090552"); (of_string "5381016286.88982");  -.(of_string "1.92789") |];
     [| (of_string "181.97980085"); (of_string "2106641364.33548");   (of_string "0.59381") |];
     [| (of_string "100.46645683"); (of_string "1295977422.83429");  -.(of_string "2.04411") |];
     [| (of_string "355.43299958");  (of_string "689050774.93988");   (of_string "0.94264") |];
     [|  (of_string "34.35151874");  (of_string "109256603.77991"); -.(of_string "30.60378") |];
     [|  (of_string "50.07744430");   (of_string "43996098.55732");  (of_string "75.61614") |];
     [| (of_string "314.05500511");   (of_string "15424811.93933");  -.(of_string "1.75083") |];
     [| (of_string "304.34866548");    (of_string "7865503.20744");   (of_string "0.21103") |] |]

and e =
  [| [|   (of_string "0.2056317526");  (of_string "0.0002040653");    -.(of_string "28349e-10") |];
     [|   (of_string "0.0067719164"); -.(of_string "0.0004776521");     (of_string "98127e-10") |];
     [|   (of_string "0.0167086342"); -.(of_string "0.0004203654"); -.(of_string "0.0000126734") |];
     [|   (of_string "0.0934006477");  (of_string "0.0009048438");    -.(of_string "80641e-10") |];
     [|   (of_string "0.0484979255");  (of_string "0.0016322542"); -.(of_string "0.0000471366") |];
     [|   (of_string "0.0555481426"); -.(of_string "0.0034664062"); -.(of_string "0.0000643639") |];
     [|   (of_string "0.0463812221"); -.(of_string "0.0002729293");  (of_string "0.0000078913") |];
     [|   (of_string "0.0094557470");  (of_string "0.0000603263");           (of_string "0.0") |] |]

and pi =
  [| [|  (of_string "77.45611904");  (of_string "5719.11590");   -.(of_string "4.83016") |];
     [| (of_string "131.56370300");   (of_string "175.48640"); -.(of_string "498.48184") |];
     [| (of_string "102.93734808"); (of_string "11612.35290");   (of_string "53.27577") |];
     [| (of_string "336.06023395"); (of_string "15980.45908");  -.(of_string "62.32800") |];
     [|  (of_string "14.33120687");  (of_string "7758.75163");  (of_string "259.95938") |];
     [|  (of_string "93.05723748"); (of_string "20395.49439");  (of_string "190.25952") |];
     [| (of_string "173.00529106");  (of_string "3215.56238");  -.(of_string "34.09288") |];
     [|  (of_string "48.12027554");  (of_string "1050.71912");   (of_string "27.39717") |] |]
and dinc =
  [| [|   (of_string "7.00498625"); -.(of_string "214.25629");   (of_string "0.28977") |];
     [|   (of_string "3.39466189");  -.(of_string "30.84437"); -.(of_string "11.67836") |];
     [|          (of_string "0.0");  (of_string "469.97289");  -.(of_string "3.35053") |];
     [|   (of_string "1.84972648"); -.(of_string "293.31722");  -.(of_string "8.11830") |];
     [|   (of_string "1.30326698");  -.(of_string "71.55890");  (of_string "11.95297") |];
     [|   (of_string "2.48887878");   (of_string "91.85195"); -.(of_string "17.66225") |];
     [|   (of_string "0.77319689");  -.(of_string "60.72723");   (of_string "1.25759") |];
     [|   (of_string "1.76995259");    (of_string "8.12333");   (of_string "0.08135") |] |]

and omega =
  [| [|  (of_string "48.33089304");  -.(of_string "4515.21727");  -.(of_string "31.79892") |];
     [|  (of_string "76.67992019"); -.(of_string "10008.48154");  -.(of_string "51.32614") |];
     [| (of_string "174.87317577");  -.(of_string "8679.27034");   (of_string "15.34191") |];
     [|  (of_string "49.55809321"); -.(of_string "10620.90088"); -.(of_string "230.57416") |];
     [| (of_string "100.46440702");   (of_string "6362.03561");  (of_string "326.52178") |];
     [| (of_string "113.66550252");  -.(of_string "9240.19942");  -.(of_string "66.23743") |];
     [|  (of_string "74.00595701");   (of_string "2669.15033");  (of_string "145.93964") |];
     [| (of_string "131.78405702");   -.(of_string "221.94322");   -.(of_string "0.78728") |] |]

(* tables for trigonometric terms to be added to the mean elements
   of the semi-major axes. *)
and kp =
  [| [| (of_string "69613.0");  (of_string "75645.0"); (of_string "88306.0"); (of_string "59899.0"); (of_string "15746.0"); (of_string "71087.0"); (of_string "142173.0");  (of_string "3086.0");    (of_string "0.0") |];
     [| (of_string "21863.0");  (of_string "32794.0"); (of_string "26934.0"); (of_string "10931.0"); (of_string "26250.0"); (of_string "43725.0");  (of_string "53867.0"); (of_string "28939.0");    (of_string "0.0") |];
     [| (of_string "16002.0");  (of_string "21863.0"); (of_string "32004.0"); (of_string "10931.0"); (of_string "14529.0"); (of_string "16368.0");  (of_string "15318.0"); (of_string "32794.0");    (of_string "0.0") |];
     [|  (of_string "6345.0");   (of_string "7818.0"); (of_string "15636.0");  (of_string "7077.0");  (of_string "8184.0"); (of_string "14163.0");   (of_string "1107.0");  (of_string "4872.0");    (of_string "0.0") |];
     [|  (of_string "1760.0");   (of_string "1454.0");  (of_string "1167.0");   (of_string "880.0");   (of_string "287.0");  (of_string "2640.0");     (of_string "19.0");  (of_string "2047.0"); (of_string "1454.0") |];
     [|   (of_string "574.0");      (of_string "0.0");   (of_string "880.0");   (of_string "287.0");    (of_string "19.0");  (of_string "1760.0");   (of_string "1167.0");   (of_string "306.0");  (of_string "574.0") |];
     [|   (of_string "204.0");      (of_string "0.0");   (of_string "177.0");  (of_string "1265.0");     (of_string "4.0");   (of_string "385.0");    (of_string "200.0");   (of_string "208.0");  (of_string "204.0") |];
     [|     (of_string "0.0");    (of_string "102.0");   (of_string "106.0");     (of_string "4.0");    (of_string "98.0");  (of_string "1367.0");    (of_string "487.0");   (of_string "204.0");    (of_string "0.0") |] |]

and ca =
  [| [|       (of_string "4.0");    -.(of_string "13.0");    (of_string "11.0");    -.(of_string "9.0");    -.(of_string "9.0");    -.(of_string "3.0");    -.(of_string "1.0");     (of_string "4.0");    (of_string "0.0") |];
     [|    -.(of_string "156.0");     (of_string "59.0");   -.(of_string "42.0");     (of_string "6.0");    (of_string "19.0");   -.(of_string "20.0");   -.(of_string "10.0");   -.(of_string "12.0");    (of_string "0.0") |];
     [|      (of_string "64.0");   -.(of_string "152.0");    (of_string "62.0");    -.(of_string "8.0");    (of_string "32.0");   -.(of_string "41.0");    (of_string "19.0");   -.(of_string "11.0");    (of_string "0.0") |];
     [|     (of_string "124.0");    (of_string "621.0");  -.(of_string "145.0");   (of_string "208.0");    (of_string "54.0");   -.(of_string "57.0");    (of_string "30.0");    (of_string "15.0");    (of_string "0.0") |];
     [|  -.(of_string "23437.0");  -.(of_string "2634.0");  (of_string "6601.0");  (of_string "6259.0"); -.(of_string "1507.0"); -.(of_string "1821.0");  (of_string "2620.0"); -.(of_string "2115.0");-.(of_string "1489.0") |];
     [|   (of_string "62911.0");-.(of_string "119919.0"); (of_string "79336.0"); (of_string "17814.0");-.(of_string "24241.0"); (of_string "12068.0");  (of_string "8306.0"); -.(of_string "4893.0"); (of_string "8902.0") |];
     [|  (of_string "389061.0");-.(of_string "262125.0");-.(of_string "44088.0");  (of_string "8387.0");-.(of_string "22976.0"); -.(of_string "2093.0");  -.(of_string "615.0"); -.(of_string "9720.0"); (of_string "6633.0") |];
     [| -.(of_string "412235.0");-.(of_string "157046.0");-.(of_string "31430.0"); (of_string "37817.0"); -.(of_string "9740.0");   -.(of_string "13.0"); -.(of_string "7449.0");  (of_string "9644.0");    (of_string "0.0") |] |]

and sa =
  [| [|     -.(of_string "29.0");    -.(of_string "1.0");     (of_string "9.0");     (of_string "6.0");    -.(of_string "6.0");     (of_string "5.0");     (of_string "4.0");     (of_string "0.0");    (of_string "0.0") |];
     [|     -.(of_string "48.0");  -.(of_string "125.0");   -.(of_string "26.0");   -.(of_string "37.0");    (of_string "18.0");   -.(of_string "13.0");   -.(of_string "20.0");    -.(of_string "2.0");    (of_string "0.0") |];
     [|    -.(of_string "150.0");   -.(of_string "46.0");    (of_string "68.0");    (of_string "54.0");    (of_string "14.0");    (of_string "24.0");   -.(of_string "28.0");    (of_string "22.0");    (of_string "0.0") |];
     [|    -.(of_string "621.0");   (of_string "532.0");  -.(of_string "694.0");   -.(of_string "20.0");   (of_string "192.0");   -.(of_string "94.0");    (of_string "71.0");   -.(of_string "73.0");    (of_string "0.0") |];
     [|  -.(of_string "14614.0");-.(of_string "19828.0"); -.(of_string "5869.0");  (of_string "1881.0"); -.(of_string "4372.0"); -.(of_string "2255.0");   (of_string "782.0");   (of_string "930.0");  (of_string "913.0") |];
     [|  (of_string "139737.0");     (of_string "0.0"); (of_string "24667.0"); (of_string "51123.0"); -.(of_string "5102.0");  (of_string "7429.0"); -.(of_string "4095.0"); -.(of_string "1976.0");-.(of_string "9566.0") |];
     [| -.(of_string "138081.0");     (of_string "0.0"); (of_string "37205.0");-.(of_string "49039.0");-.(of_string "41901.0");-.(of_string "33872.0");-.(of_string "27037.0");-.(of_string "12474.0");(of_string "18797.0") |];
     [|       (of_string "0.0"); (of_string "28492.0");(of_string "133236.0"); (of_string "69654.0"); (of_string "52322.0");-.(of_string "49577.0");-.(of_string "26430.0"); -.(of_string "3593.0");    (of_string "0.0") |] |]

(* tables giving the trigonometric terms to be added to the mean elements of
   the mean longitudes . *)
and kq =
  [| [|  (of_string "3086.0"); (of_string "15746.0"); (of_string "69613.0"); (of_string "59899.0"); (of_string "75645.0"); (of_string "88306.0"); (of_string "12661.0"); (of_string "2658.0");  (of_string "0.0");   (of_string "0.0") |];
     [| (of_string "21863.0"); (of_string "32794.0"); (of_string "10931.0");    (of_string "73.0");  (of_string "4387.0"); (of_string "26934.0");  (of_string "1473.0"); (of_string "2157.0");  (of_string "0.0");   (of_string "0.0") |];
     [|    (of_string "10.0"); (of_string "16002.0"); (of_string "21863.0"); (of_string "10931.0");  (of_string "1473.0"); (of_string "32004.0");  (of_string "4387.0");   (of_string "73.0");  (of_string "0.0");   (of_string "0.0") |];
     [|    (of_string "10.0");  (of_string "6345.0");  (of_string "7818.0");  (of_string "1107.0"); (of_string "15636.0");  (of_string "7077.0");  (of_string "8184.0");  (of_string "532.0"); (of_string "10.0");   (of_string "0.0") |];
     [|    (of_string "19.0");  (of_string "1760.0");  (of_string "1454.0");   (of_string "287.0");  (of_string "1167.0");   (of_string "880.0");   (of_string "574.0"); (of_string "2640.0"); (of_string "19.0");(of_string "1454.0") |];
     [|    (of_string "19.0");   (of_string "574.0");   (of_string "287.0");   (of_string "306.0");  (of_string "1760.0");    (of_string "12.0");    (of_string "31.0");   (of_string "38.0"); (of_string "19.0"); (of_string "574.0") |];
     [|     (of_string "4.0");   (of_string "204.0");   (of_string "177.0");     (of_string "8.0");    (of_string "31.0");   (of_string "200.0");  (of_string "1265.0");  (of_string "102.0");  (of_string "4.0"); (of_string "204.0") |];
     [|     (of_string "4.0");   (of_string "102.0");   (of_string "106.0");     (of_string "8.0");    (of_string "98.0");  (of_string "1367.0");   (of_string "487.0");  (of_string "204.0");  (of_string "4.0"); (of_string "102.0") |] |]

and cl =
  [| [|      (of_string "21.0");   -.(of_string "95.0"); -.(of_string "157.0");   (of_string "41.0");   -.(of_string "5.0");   (of_string "42.0");   (of_string "23.0");   (of_string "30.0");     (of_string "0.0");    (of_string "0.0") |];
     [|    -.(of_string "160.0");  -.(of_string "313.0"); -.(of_string "235.0");   (of_string "60.0");  -.(of_string "74.0");  -.(of_string "76.0");  -.(of_string "27.0");   (of_string "34.0");     (of_string "0.0");    (of_string "0.0") |];
     [|    -.(of_string "325.0");  -.(of_string "322.0");  -.(of_string "79.0");  (of_string "232.0");  -.(of_string "52.0");   (of_string "97.0");   (of_string "55.0");  -.(of_string "41.0");     (of_string "0.0");    (of_string "0.0") |];
     [|    (of_string "2268.0");  -.(of_string "979.0");  (of_string "802.0");  (of_string "602.0"); -.(of_string "668.0");  -.(of_string "33.0");  (of_string "345.0");  (of_string "201.0");   -.(of_string "55.0");    (of_string "0.0") |];
     [|    (of_string "7610.0"); -.(of_string "4997.0");-.(of_string "7689.0");-.(of_string "5841.0");-.(of_string "2617.0"); (of_string "1115.0"); -.(of_string "748.0"); -.(of_string "607.0");  (of_string "6074.0");  (of_string "354.0") |];
     [|  -.(of_string "18549.0"); (of_string "30125.0");(of_string "20012.0"); -.(of_string "730.0");  (of_string "824.0");   (of_string "23.0"); (of_string "1289.0"); -.(of_string "352.0");-.(of_string "14767.0");-.(of_string "2062.0") |];
     [| -.(of_string "135245.0");-.(of_string "14594.0"); (of_string "4197.0");-.(of_string "4030.0");-.(of_string "5630.0");-.(of_string "2898.0"); (of_string "2540.0"); -.(of_string "306.0");  (of_string "2939.0"); (of_string "1986.0") |];
     [|   (of_string "89948.0");  (of_string "2103.0"); (of_string "8963.0"); (of_string "2695.0"); (of_string "3682.0"); (of_string "1648.0");  (of_string "866.0"); -.(of_string "154.0"); -.(of_string "1963.0"); -.(of_string "283.0") |] |]

and sl =
  [| [|   -.(of_string "342.0");   (of_string "136.0");  -.(of_string "23.0");   (of_string "62.0");   (of_string "66.0");  -.(of_string "52.0");  -.(of_string "33.0");   (of_string "17.0");     (of_string "0.0");    (of_string "0.0") |];
     [|    (of_string "524.0");  -.(of_string "149.0");  -.(of_string "35.0");  (of_string "117.0");  (of_string "151.0");  (of_string "122.0");  -.(of_string "71.0");  -.(of_string "62.0");     (of_string "0.0");    (of_string "0.0") |];
     [|   -.(of_string "105.0");  -.(of_string "137.0");  (of_string "258.0");   (of_string "35.0"); -.(of_string "116.0");  -.(of_string "88.0"); -.(of_string "112.0");  -.(of_string "80.0");     (of_string "0.0");    (of_string "0.0") |];
     [|    (of_string "854.0");  -.(of_string "205.0"); -.(of_string "936.0"); -.(of_string "240.0");  (of_string "140.0"); -.(of_string "341.0");  -.(of_string "97.0"); -.(of_string "232.0");   (of_string "536.0");    (of_string "0.0") |];
     [| -.(of_string "56980.0");  (of_string "8016.0"); (of_string "1012.0"); (of_string "1448.0");-.(of_string "3024.0");-.(of_string "3710.0");  (of_string "318.0");  (of_string "503.0");  (of_string "3767.0");  (of_string "577.0") |];
     [| (of_string "138606.0");-.(of_string "13478.0");-.(of_string "4964.0"); (of_string "1441.0");-.(of_string "1319.0");-.(of_string "1482.0");  (of_string "427.0"); (of_string "1236.0"); -.(of_string "9167.0");-.(of_string "1918.0") |];
     [|  (of_string "71234.0");-.(of_string "41116.0"); (of_string "5334.0");-.(of_string "4935.0");-.(of_string "1848.0");   (of_string "66.0");  (of_string "434.0");-.(of_string "1748.0");  (of_string "3780.0"); -.(of_string "701.0") |];
     [| -.(of_string "47645.0"); (of_string "11647.0"); (of_string "2166.0"); (of_string "3194.0");  (of_string "679.0");    (of_string "0.0"); -.(of_string "244.0"); -.(of_string "419.0"); -.(of_string "2531.0");   (of_string "48.0") |] |]


(* Normalize angle into the range -pi <= A < +pi. *)
let anpm a =
  let w = mod_float a twopi in
    if abs_float w >= pic then begin
      if a < (of_string "0.0") then
        w +. twopi
      else
        w -. twopi
    end else
      w

(* The reference frame is equatorial and is with respect to the
 *    mean equator and equinox of epoch j2000. *)
let planetpv epoch np pv =
  (* time: julian millennia since j2000. *)
  let t = ((epoch.(0) -. j2000) +. epoch.(1)) /. jmillenia in
    (*  compute the mean elements. *)
  let da  = ref (a.(np).(0) +. (a.(np).(1) +. a.(np).(2) *. t ) *. t)
  and dl  = ref (((of_string "3600.0") *. dlm.(np).(0) +. (dlm.(np).(1) +. dlm.(np).(2) *. t ) *. t) *. a2r)
  and de  = e.(np).(0) +. (e.(np).(1) +. e.(np).(2) *. t ) *. t
  and dp  = anpm (((of_string "3600.0") *. pi.(np).(0) +. (pi.(np).(1) +. pi.(np).(2) *. t ) *. t ) *. a2r )
  and  di  = ((of_string "3600.0") *. dinc.(np).(0) +. (dinc.(np).(1) +. dinc.(np).(2) *. t ) *. t ) *. a2r
  and doh = anpm (((of_string "3600.0") *. omega.(np).(0) +. (omega.(np).(1) +. omega.(np).(2) *. t ) *. t ) *. a2r )
              (* apply the trigonometric terms. *)
  and dmu = (of_string "0.35953620") *. t in

  (* loop invariant *)
  let kp = kp.(np) and kq = kq.(np) and ca = ca.(np) and sa = sa.(np)
  and cl = cl.(np) and sl = sl.(np) in
    for k = 0 to 7 do
      let arga = kp.(k) *. dmu
      and  argl = kq.(k) *. dmu in
        da := !da +. (ca.(k) *. cos arga +. sa.(k) *. sin arga) *. (of_string "0.0000001");
        dl := !dl +. (cl.(k) *. cos argl +. sl.(k) *. sin argl) *. (of_string "0.0000001")
    done;
    begin let arga = kp.(8) *. dmu in
      da := !da +. t *. (ca.(8) *. cos arga  +. sa.(8) *. sin arga ) *. (of_string "0.0000001");
      for k = 8 to 9 do
        let argl = kq.(k) *. dmu in
          dl := !dl +. t *. ( cl.(k) *. cos argl +. sl.(k) *. sin argl ) *. (of_string "0.0000001")
      done;
    end;


    dl := mod_float !dl twopi;

    (* iterative solution of kepler's equation to get eccentric anomaly. *)
    let am = !dl -. dp in
    let ae = ref (am +. de *. sin am)
    and k = ref 0 in
    let dae = ref ((am -. !ae +. de *. sin !ae) /. ((of_string "1.0") -. de *. cos !ae)) in
      ae := !ae +. !dae;
      incr k;
      while !k < 10 || abs_float !dae >= (of_string "1e-6") do
        dae := (am -. !ae +. de *. sin !ae) /. ((of_string "1.0") -. de *. cos !ae);
        ae := !ae +. !dae;
        incr k
      done;

      (* true anomaly. *)
      let ae2 = !ae /. (of_string "2.0") in
      let at  = (of_string "2.0") *. atan2 (sqrt (((of_string "1.0") +. de) /. ((of_string "1.0") -. de)) *. sin ae2)  (cos ae2)
                  (* distance (au) and speed (radians per day). *)
      and r = !da *. ((of_string "1.0") -. de *. cos !ae)
      and v = gaussk *. sqrt (((of_string "1.0") +. (of_string "1.0") /. amas.(np) ) /. (!da *. !da *. !da))
      and si2   = sin (di /. (of_string "2.0")) in
      let xq = si2 *. cos doh
      and xp = si2 *. sin doh
      and tl = at +. dp in
      let xsw = sin tl
      and xcw = cos tl in
      let xm2  = (of_string "2.0") *. (xp *. xcw -. xq *. xsw )
      and xf = !da /. sqrt ((of_string "1.0") -. de *. de)
      and ci2 = cos (di /. (of_string "2.0")) in
      let xms = (de *. sin dp +. xsw) *. xf
      and xmc = (de *. cos dp  +. xcw) *. xf
      and xpxq2 = (of_string "2.0") *. xp *. xq in

      (* position (j2000 ecliptic x,y,z in au). *)
      let x = r *. (xcw -. xm2 *. xp)
      and y = r *. (xsw +. xm2 *. xq)
      and z = r *. (-.xm2 *. ci2) in

        (* rotate to equatorial. *)
        pv.(0).(0) <- x;
        pv.(0).(1) <- y *. coseps -. z *. sineps;
        pv.(0).(2) <- y *. sineps +. z *. coseps;

        (* velocity (j2000 ecliptic xdot,ydot,zdot in au/d). *)
        let x = v *. ((-.(of_string "1.0") +. (of_string "2.0") *. xp *. xp) *. xms +. xpxq2 *. xmc)
        and y = v *. (( (of_string "1.0") -. (of_string "2.0") *. xq *. xq ) *. xmc -. xpxq2 *. xms)
        and z = v *. ((of_string "2.0") *. ci2 *. (xp *. xms +. xq *. xmc)) in

          (* rotate to equatorial *)
          pv.(1).(0) <- x;
          pv.(1).(1) <- y *. coseps -. z *. sineps;
          pv.(1).(2) <- y *. sineps +. z *. coseps


(* Computes RA, Declination, and distance from a state vector returned by
 * planetpv. *)
let radecdist state rdd =
  (* Distance *)
  rdd.(2) <- sqrt (state.(0).(0) *. state.(0).(0)
                 +. state.(0).(1) *. state.(0).(1)
                 +. state.(0).(2) *. state.(0).(2));
  (* RA *)
  rdd.(0) <- atan2 state.(0).(1) state.(0).(0) *. r2h;
  if rdd.(0) < (of_string "0.0") then rdd.(0) <- rdd.(0) +. (of_string "24.0");

  (* Declination *)
  rdd.(1) <- asin (state.(0).(2) /. rdd.(2)) *. r2d



(* Entry point. Calculate RA and Dec for noon on every day in 1900-2100 *)

let run i =
  let jd = [| (of_string "0.0"); (of_string "0.0") |]
  and pv = [| [| (of_string "0.0"); (of_string "0.0"); (of_string "0.0") |]; [| (of_string "0.0"); (of_string "0.0"); (of_string "0.0") |] |]
  and position = [| (of_string "0.0"); (of_string "0.0"); (of_string "0.0") |] in
  Array.init i
    (fun i ->
       jd.(0) <- j2000 +. (float (i + 1));
       jd.(1) <- (of_string "0.0");
       Array.init 8
         (fun p ->
            planetpv jd p pv;
            radecdist pv position;
            ( position.(0), position.(1) )))


let () =
  let days = 250000 * Array.length Sys.argv in
  let jd = [| 0.0; 0.0 |]
  and pv = [| [| 0.0; 0.0; 0.0 |]; [| 0.0; 0.0; 0.0 |] |]
  and position = [| 0.0; 0.0; 0.0 |] in
  let sra = ref 0.0 and sdec = ref 0.0 and sv = ref 0.0 in
  for i = 0 to days - 1 do
    jd.(0) <- j2000 +. (float (i + 1));
    jd.(1) <- 0.0;
    for p = 0 to 7 do
      planetpv jd p pv;
      radecdist pv position;
      if i = 0 then Printf.printf "%s %s\n" (show position.(0)) (show position.(1));
      sra := !sra +. position.(0);
      sdec := !sdec +. position.(1);
      sv := !sv +. (pv.(1).(0) +. pv.(1).(1) +. pv.(1).(2))
    done
  done;
  Printf.printf "days %d\nsum ra %s\nsum dec %s\nsum v %s\n" days (show !sra) (show !sdec) (show !sv)
