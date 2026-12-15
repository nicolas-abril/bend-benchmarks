(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's num_analysis/k_means.ml and k_means_ds.ml
   (OCamlPro/operf-micro @ 037f56c493; Akinori ABE's, MIT, LICENSES/
   operf-micro-num_analysis-MIT). Licence: MIT.
   Build: ocamlfind ocamlopt -I .. ../f32.ml k_means_ds.ml k_means_f32.ml -o k_means_f32 *)

(* changed for nicolas-abril/bend-benchmarks: k_means.ml's functions
   unchanged but computed in single precision (open F32), the data set's
   values rounded to float32, and a driver that runs main RUNS times and
   prints what the Bend port prints: rounds, means, show_result's table. *)

open F32

let iter2 f x y = Array.iteri (fun i xi -> f xi y.(i)) x

let foldi f init x =
  snd (Array.fold_left (fun (i, acc) xi -> (i+1, f i acc xi)) (0, init) x)

let min f x =
  foldi
    (fun i (i0, v0) xi -> let v = f xi in if v0 > v then (i, v) else (i0, v0))
    (-1, max_float) x

let fold_left2 f init x y = foldi (fun i acc xi -> f acc xi y.(i)) init x

let map2_sum f = fold_left2 (fun acc xi yi -> acc +. f xi yi) 0.0


(** [distance x y] returns the square of the L2 norm of the distance between
    vectors [x] and [y], i.e., [||x - y||^2]. *)
let distance = map2_sum (fun xi yi -> let diff = xi -. yi in diff *. diff)

(** [kmeans k xs] performs [k]-means clustering algorithm for data set [xs].
    @return [(means, cs)] where [means] is an array of mean vectors, and [cs] is
    an array such that the [i]-th element is the class number of [xs.(i)]. *)
let kmeans k xs =
  let d = Array.length xs.(0) in (* the dimension of a sample *)
  let calc_means cs = (* Compute the mean of each class *)
    let z = Array.init k (fun _ -> (ref 0, Array.make d 0.0)) in
    let sum_up ci xi =
      let (n, sum) = z.(ci) in
      Array.iteri (fun j xij -> sum.(j) <- sum.(j) +. xij) xi; (* sum += xi *)
      incr n
    in
    let normalize (n, sum) =
      let c = 1.0 /. float !n in
      Array.map (( *. ) c) sum
    in
    iter2 sum_up cs xs;
    Array.map normalize z
  in
  let update means cs = (* Update class assignment *)
    foldi (fun i updated xi ->
      let ci', _ = min (distance xi) means in
      if cs.(i) <> ci' then (cs.(i) <- ci' ; true) else updated)
    false xs
  in
  let m = Array.length xs in (* the number of samples *)
  let cs = Array.init m (fun i -> i mod k) in (* class assignment *)
  let rounds = ref 0 in
  let rec loop () =
    let means = calc_means cs in
    incr rounds;
    if update means cs then loop () else (means, cs)
  in
  let (means, cs) = loop () (* loop until convergence *) in
  (means, cs, !rounds)


let main () =
  let k = K_means_ds.n_classes in
  let xs = Array.map (fun (x, _) -> Array.map r x) K_means_ds.samples in
  kmeans k xs

let () =
  let runs = 6000 * Array.length Sys.argv in
  let last = ref ([||], [||], 0) and total = ref 0 in
  for _ = 1 to runs do
    last := main ();
    let (_, _, n) = !last in total := (!total + n) land 0xFFFFFFFF
  done;
  let (means, cs, rounds) = !last in
  let k = K_means_ds.n_classes in
  Printf.printf "rounds %d\nmeans" rounds;
  Array.iter (Array.iter (fun v -> Printf.printf " %s" (show v))) means;
  print_newline ();
  let ys = Array.map snd K_means_ds.samples in
  let tbl = Array.make_matrix k k 0 in
  iter2 (fun ci yi -> tbl.(ci).(yi) <- succ tbl.(ci).(yi)) cs ys;
  for prd = 0 to k - 1 do
    for ans = 0 to k - 1 do
      Printf.printf "Prediction = %d, Answer = %d: %d points\n" prd ans tbl.(prd).(ans)
    done
  done;
  Printf.printf "sum of rounds %d\n" !total
