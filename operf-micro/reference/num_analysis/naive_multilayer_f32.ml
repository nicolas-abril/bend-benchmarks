(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's num_analysis/naive_multilayer.ml and naive_multilayer_ds.ml
   (OCamlPro/operf-micro @ 037f56c493; Akinori ABE's, MIT, LICENSES/
   operf-micro-num_analysis-MIT). Licence: MIT.
   Build: ocamlfind ocamlopt -I .. ../f32.ml naive_multilayer_ds.ml naive_multilayer_f32.ml -o naive_multilayer_f32 *)

(* changed for nicolas-abril/bend-benchmarks: naive_multilayer.ml's network,
   training and activation functions unchanged but computed in single
   precision (open F32), the data set's values rounded to float32, Random
   replaced by an LCG, the random draws in the order ocamlopt evaluates
   main's list and make_layer's record (right to left: the last layer
   first, each layer's bias before its weights; spelled out here), the
   gradient check left out (main does not call it), main printing its
   commented-out error report, and a driver that runs main RUNS times and
   prints what the Bend port prints. *)

open F32

(* s' = s * 1664525 + 1013904223 mod 2^32; Random.float b is
   (s' lsr 8) * (b / 2^24); seeded with 0 *)
let lcg = ref 0
let random_float b =
  lcg := (!lcg * 1664525 + 1013904223) land 0xFFFFFFFF;
  float_of_int (!lcg lsr 8) *. (b /. 16777216.0)

let init_matrix m n f = Array.init m (fun i -> Array.init n (f i))

let matrix_size a =
  let m = Array.length a in
  let n = if m = 0 then 0 else Array.length a.(0) in
  (m, n)

let map2 f x y = Array.mapi (fun i xi -> f xi y.(i)) x

let iter2 f x y =  Array.iteri (fun i xi -> f xi y.(i)) x
let iteri2 f x y = Array.iteri (fun i xi -> f i xi y.(i)) x

let fold_left2 f init x y =
  let acc = ref init in
  for i = 0 to Array.length x - 1 do acc := f !acc x.(i) y.(i) done;
  !acc

let map_sum f =  Array.fold_left (fun acc xi -> acc +. f xi) 0.0
let map2_sum f = fold_left2 (fun acc xi yi -> acc +. f xi yi) 0.0


(* ================================================================= *
 * BLAS-like functions for linear algebraic operations
 * ================================================================= *)

(** Dot product of two vectors *)
let dot = map2_sum ( *. )

(** Execute [y := alpha * x + y] where [alpha] is a scalar, [x] and [y] are
    vectors. *)
let axpy ~alpha x y =
  let n = Array.length x in
  for i = 0 to n - 1 do y.(i) <- alpha *. x.(i) +. y.(i) done

(** [gemv a x y] computes [a * x + y] where [a] is a matrix, and [x] and [y] are
    vectors. *)
let gemv a x y = map2 (fun ai yi -> dot ai x +. yi) a y

(** [gemv_t a x] computes [a^T * x] where [a] is a matrix and [x] is a vector.
*)
let gemv_t a x =
  let (_, n) = matrix_size a in
  let y = Array.make n 0.0 in
  iter2 (fun ai xi -> axpy ~alpha:xi ai y) a x;
  y

(** [ger x y] computes outer product [x y^T] of vectors [x] and [y]. *)
let ger x y = Array.map (fun xi -> Array.map (( *. ) xi) y) x

(* ================================================================= *
 * Multilayer neural network
 * ================================================================= *)

(** A layer in a multilayer neural network *)
type layer =
  {
    actv_f : float array -> float array; (** an activation function *)
    actv_f' : float array -> float array array; (** the derivative of [actv_f]*)
    weight : float array array; (** a weight matrix *)
    bias : float array; (** a bias vector *)
  }

(** Forward propagation *)
let forwardprop lyrs x0 =
  List.fold_left
    (fun xi lyr -> lyr.actv_f (gemv lyr.weight xi lyr.bias))
    x0 lyrs

(** An error function (cross-entropy) *)
let error y t = ~-. (map2_sum (fun ti yi -> ti *. log yi) t y)

(** The derivative of an error function *)
let error' = map2 (fun yi ti -> ~-. ti /. yi)

(** Error backpropagation *)
let backprop lyrs x0 t =
  let rec calc_delta x = function
    | [] -> failwith "empty neural network"
    | [lyr] -> (* output layer *)
      let y = lyr.actv_f (gemv lyr.weight x lyr.bias) in
      let delta = gemv_t (lyr.actv_f' y) (error' y t) in
      (delta, [])
    | lyr :: ((uplyr :: _) as lyrs') -> (* hidden layer *)
      let y = lyr.actv_f (gemv lyr.weight x lyr.bias) in
      let (updelta, tl) = calc_delta y lyrs' in
      let delta = gemv_t (lyr.actv_f' y) (gemv_t uplyr.weight updelta) in
      (delta, (y, updelta) :: tl)
  in
  let (delta0, tl) = calc_delta x0 lyrs in
  (x0, delta0) :: tl

(** Update parameters in the given neural network according to the given input
    and target (stochastic gradient descent). *)
let train ~eta lyrs x0 t =
  let alpha = ~-. eta in
  let res = backprop lyrs x0 t in
  List.iter2
    (fun (x, delta) lyr ->
       let dw = ger delta x in
       let db = delta in
       iter2 (axpy ~alpha) dw lyr.weight;
       axpy ~alpha db lyr.bias)
    res lyrs

(** The hyperbolic tangent *)
let actv_tanh = Array.map tanh

(** The derivative of the hyperbolic tangent *)
let actv_tanh' z =
  let n = Array.length z in
  init_matrix n n (fun i j -> if i=j then 1.0 -. z.(i) *. z.(i) else 0.0)

(** The softmax function (used at the output layer for classification) *)
let actv_softmax x =
  let y = Array.map exp x in
  let c = 1.0 /. map_sum (fun yi -> yi) y in
  Array.map (( *. ) c) y

(** The derivative of the softmax function *)
let actv_softmax' z =
  let n = Array.length z in
  init_matrix n n
    (fun i j -> if i = j then (1.0 -. z.(i)) *. z.(i) else ~-. (z.(i) *. z.(j)))

(** A linear function (used at the output layer for regression) *)
let actv_linear x = x

(** The derivative of a linear function *)
let actv_linear z =
  let n = Array.length z in
  init_matrix n n (fun i j -> if i = j then 1.0 else 0.0)

(** Return a layer of a neural network. *)
let make_layer actv_f actv_f' dim1 dim2 =
  let rand () = random_float 2.0 -. 1.0 in
  let bias = Array.init dim2 (fun _ -> rand ()) in
  let weight = init_matrix dim2 dim1 (fun _ _ -> rand ()) in
  { actv_f; actv_f'; weight; bias; }

(** Evaluate an error *)
let evaluate lyrs samples =
  map_sum (fun (x, t) -> error (forwardprop lyrs x) t) samples

let main samples =
  let (input_dim, output_dim) =
    let (x, t) = samples.(0) in
    (Array.length x, Array.length t)
  in
  let hidden1_dim = 10 in
  let hidden2_dim = 5 in
  let l3 = make_layer actv_softmax actv_softmax' hidden2_dim output_dim in
  let l2 = make_layer actv_tanh actv_tanh' hidden1_dim hidden2_dim in
  let l1 = make_layer actv_tanh actv_tanh' input_dim hidden1_dim in
  let nnet = [l1; l2; l3] in
  for i = 1 to 1000 do
    Array.iter (fun (x, t) ->
        train ~eta:(of_string "0.01") nnet x t) samples;
    (* naive_multilayer.ml's report, commented out there *)
    if i mod 100 = 0
    then Printf.printf "Loop #%d: Error = %s\n" i (show (evaluate nnet samples))
  done;
  nnet

let bits x = Int32.to_int (Int32.bits_of_float x) land 0xFFFFFFFF
let hash h a = Array.fold_left (fun h v -> (h * 31 + bits v) land 0xFFFFFFFF) h a

(* main RUNS times (RUNS = 4 times the number of command-line words), the
   LCG going on from run to run; after each, the error and a hash of the
   weights and biases, layer by layer *)
let () =
  let samples = Array.map (fun (x, t) -> (Array.map r x, Array.map r t)) Naive_multilayer_ds.samples in
  let runs = 4 * Array.length Sys.argv in
  for k = 1 to runs do
    let nnet = main samples in
    let h = List.fold_left (fun h l -> hash (Array.fold_left hash h l.weight) l.bias) 0 nnet in
    Printf.printf "run %d: error %s, weights hash %d\n" k (show (evaluate nnet samples)) h
  done
