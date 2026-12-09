# Copyright 2026, David Goodwin. All rights reserved.
#
# BSD 3-Clause License
#
# Redistribution and use in source and binary forms, with or without
# modification, are permitted provided that the following conditions are met:
# 1. Redistributions of source code must retain the above copyright notice, this
#    list of conditions and the following disclaimer.
# 2. Redistributions in binary form must reproduce the above copyright notice,
#    this list of conditions and the following disclaimer in the documentation
#    and/or other materials provided with the distribution.
# 3. Neither the name of the copyright holder nor the names of its
#    contributors may be used to endorse or promote products derived from
#    this software without specific prior written permission.
# THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
# AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
# IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
# DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
# FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
# DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
# SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
# CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
# OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
# OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

# The up-to-date version of this script is available at:
# https://github.com/deadeyegoodwin/godot-util/blob/main/smooth_curve/smooth_curve.gd

# Generate a smooth Curve3D from a set of points. The curve will pass through
# all points and will be continuous at the first and second derivative at
# each of those points. [ see following description for exceptions ]
#
# Derived from Kirby Baker’s Mathematics of Computer Graphics course at UCLA.
# https://www.math.ucla.edu/%7Ebaker/149.1.02w/handouts/dd_splines.pdf.
# Following descriptions use the same convention for variable names: S is the
# ordered list of points specified explicitly by the user (using
# append_point()) that must lie on the generated curve. S[i] is the i'th
# such point. B is the ordered list of "control points" calculated based
# on the above reference. B[i] is the control point for the corresponding S[i].
# All B[i]'s must be (re)calculated whenever a new point is specified.
# From the S and B values the Curve3D control points are (re)calculated
# for '_curve'.
#
# Optionally the direction that the curve leaves the start point and/or the
# direction that the curve enters the end point can be set
# (see set_start_point_exit_direction() and set_end_point_entry_direction()). If
# both values are set and the curve contains only 3 points, then only C1 continuity
# (velocity) is guarenteed at S[1].
#
# Possible improvements: Currently recompute the inverse matrix every time a point is added,
# for a large number of points this could become a performance issue. One solution is
# to cache inverse matrices so any given size is only computed once. Another solution is to
# note that, in practice, adding a new point only impacts the B values for the previous
# 'n' points, where 'n' is on the order of 4-8. So could limit recalculation of B's to only
# the last 'n' points, which would limit the maximum size inverse to be order 'n' (and it
# could also be cached).
#
class_name SmoothCurve extends RefCounted

# The Curve3D representing the curve that contains the specified points, S.
# This curve is lazily smoothed by adjusting the in/out control points for each
# S[i] in the Curve3D.
var _curve : Curve3D = Curve3D.new()

# True if new points have been added since the curve has been smoothed.
var _needs_smoothing : bool = false

# Optional required exit and entry directions for the curve at the start
# and end point, respectively. The default is Vector3.ZERO which indiates that
# the direction of the curve exiting/entering the start/end point is not
# restrained.
var _start_point_exit_direction : Vector3 = Vector3.ZERO
var _end_point_entry_direction : Vector3 = Vector3.ZERO

# Remove all points from the curve.
func reset() -> void:
	_curve.clear_points()
	_start_point_exit_direction = Vector3.ZERO
	_end_point_entry_direction = Vector3.ZERO
	_needs_smoothing = false

# Set the curve's tangent direction exiting the start point. Set to Vector3.ZERO
# to remove restriction on exit direction.
func set_start_point_exit_direction(dir : Vector3) -> void:
	_start_point_exit_direction = (
		dir.normalized() if dir.length_squared() > 0.0 else Vector3.ZERO)
	_needs_smoothing = true

# Set the curve's tangent direction entering the end point. Set to Vector3.ZERO
# to remove restriction on entry direction.
func set_end_point_entry_direction(dir : Vector3) -> void:
	_end_point_entry_direction = (
		dir.normalized() if dir.length_squared() > 0.0 else Vector3.ZERO)
	_needs_smoothing = true

# Append a point to the list of points required to be on the curve (that is,
# append a point to S).
func append_point(pt : Vector3) -> void:
	_curve.add_point(pt)
	_needs_smoothing = true

# Update the position of the last added point, if any.
func update_last_point(pt : Vector3) -> void:
	if _curve.point_count > 0:
		_curve.set_point_position(_curve.point_count - 1, pt)
		_needs_smoothing = true

# Return the number of points added to the curve by 'append_point()'.
func point_count() -> int:
	return _curve.point_count

# Return the distance from the 'idx' point on the curve to a given point, 'pt'.
# Return NAN if 'idx' is not the index of a point on the curve.
func point_distance(idx : int, pt : Vector3) -> float:
	assert((idx >= 0) and (idx < _curve.point_count))
	if (idx < 0) or (idx >= _curve.point_count):
		return NAN
	return pt.distance_to(_curve.get_point_position(idx))

# Return the Curve3D representing the smooth curve.
func curve() -> Curve3D:
	# Lazily smooth the curve if needed...
	if _needs_smoothing:
		_needs_smoothing = false

		# _curve contains the S points. Overwrite existing in/out control points for each of those
		# points by first calculating B from S, and then calculating Curve3D control points from
		# B and S.
		var n := _curve.point_count
		if n < 2:
			# 1-point curve: use the point directly.
			pass
		elif n == 2:
			# 2-point curve: apply entry/exit directions for the end/start points.
			var p0 := _curve.get_point_position(0)
			var p1 := _curve.get_point_position(1)
			var handle_len := p0.distance_to(p1) / 3.0
			_curve.set_point_in(0, Vector3.ZERO)
			_curve.set_point_out(
				0, _start_point_exit_direction * handle_len
				if _start_point_exit_direction != Vector3.ZERO else Vector3.ZERO)
			_curve.set_point_in(
				1, -_end_point_entry_direction * handle_len
				if _end_point_entry_direction != Vector3.ZERO else Vector3.ZERO)
			_curve.set_point_out(1, Vector3.ZERO)
		elif ((n == 3) and
				(_start_point_exit_direction != Vector3.ZERO) and
				(_end_point_entry_direction != Vector3.ZERO)):
			# 3-point curve that is over-constrained because both entry/exit
			# directions are specified. In this case can guarentee only C1
			# velocity continuity across S[1].
			var p0 := _curve.get_point_position(0)
			var p1 := _curve.get_point_position(1)
			var p2 := _curve.get_point_position(2)

			var d0 := p0.distance_to(p1)
			var d1 := p1.distance_to(p2)

			var mid_dir := (p2 - p0).normalized()
			if mid_dir == Vector3.ZERO:
				mid_dir = (
					(_start_point_exit_direction + _end_point_entry_direction) * 0.5).normalized()

			_curve.set_point_in(0, Vector3.ZERO)
			_curve.set_point_out(0, _start_point_exit_direction * (d0 / 3.0))

			_curve.set_point_in(1, -mid_dir * (d0 / 3.0))
			_curve.set_point_out(1, mid_dir * (d1 / 3.0))

			_curve.set_point_in(2, -_end_point_entry_direction * (d1 / 3.0))
			_curve.set_point_out(2, Vector3.ZERO)
		else:
			# 3-point curve with no entry/exit direction; or 3-point curve with
			# either, but not both, entry/exit direction; or 4+-point curve
			var B : Array[Vector3] = []
			B.resize(n)
			B[0] = _curve.get_point_position(0)
			B[n - 1] = _curve.get_point_position(n - 1)

			# Index range [first_free .. last_free] of B[i] that remain unknown
			var first_free := 1
			var last_free := n - 2

			if _start_point_exit_direction != Vector3.ZERO:
				var d0 := _curve.get_point_position(0).distance_to(_curve.get_point_position(1))
				B[1] = B[0] + _start_point_exit_direction * d0
				first_free = 2

			if _end_point_entry_direction != Vector3.ZERO:
				var dn := _curve.get_point_position(n - 2).distance_to(_curve.get_point_position(n - 1))
				B[n - 2] = B[n - 1] - _end_point_entry_direction * dn
				last_free = n - 3

			var num_free := last_free - first_free + 1
			if num_free == 1:
				# With 3 points only B[1] needs to be calculated. We have:
				# S[1] = 1/6 B[0] + 2/3 B[1] + 1/6 B[2]
				# -> S[1] = 1/6 S[0] + 2/3 B[1] + 1/6 S[2]
				# -> B[1] = 3/2 (S[1] - 1/6 (S[0] + S[2]))
				var k := first_free
				var pt := _curve.get_point_position(k)
				B[k] = (6.0 * pt - B[k - 1] - B[k + 1]) / 4.0
			elif num_free >= 2:
				# With 2 or more free points, multiple B[i] must be solved for simultaneously using
				# AB = S*, where S* is an nx1 matrix calculated from S, and A is the  "1 4 1" nxn
				# square matrix:
				#
				#   [ 4 1 0 0 0 ...
				#     1 4 1 0 0 ...
				#     0 1 4 1 0 ...
				#          ...
				#     ... 0 1 4 1 0
				#     ...   0 1 4 1
				#     ...     0 1 4 ]
				#
				# The order of A is n - 2. To solve for B need to find the inverse of A and
				# use: B = A'S*, where A' is the inverse of A. In general finding the inverse of a
				# matrix is difficult, but because of the regular structure of the "1 4 1" matrix
				# it is straight-forward.
				var inverse := _inverse_4_1_4(num_free)
				var inverse_denominator : int = inverse[-1]

				var Sstar : Array[Vector3] = []
				for i in range(first_free, last_free + 1):
					var rhs := 6.0 * _curve.get_point_position(i)
					if i == first_free:
						rhs -= B[first_free - 1]
					if i == last_free:
						rhs -= B[last_free + 1]
					Sstar.append(rhs)

				for r in range(num_free):
					var inverse_row : Array[int] = inverse[r]
					var b := Vector3.ZERO
					for c in range(num_free):
						b += inverse_row[c] * Sstar[c] / inverse_denominator
					B[first_free + r] = b

			# From S and B, set in/out control points for _curve.
			for i in range(n):
				var pt := _curve.get_point_position(i)
				if i == 0:
					_curve.set_point_in(i, Vector3.ZERO)
				else:
					var cp_in : Vector3 = ((1.0 / 3.0) * B[i - 1]) + ((2.0 / 3.0) * B[i])
					_curve.set_point_in(i, cp_in - pt)
				if i == (n - 1):
					_curve.set_point_out(i, Vector3.ZERO)
				else:
					var cp_out : Vector3 = ((2.0 / 3.0) * B[i]) + ((1.0 / 3.0) * B[i + 1])
					_curve.set_point_out(i, cp_out - pt)
	return _curve

# Return the inverse of the "4 1 4" matrix of size 'order'. 'order' must be >= 2. Return
# value as an array. First 'order' entries are the rows of the inverse matrix, each row
# represented by an Array[int]. The row values represent the numerator of the element.
# The last returned array entry is an 'int' that represents the denominator of each element.
# An empty Array is returned if there is an error.
func _inverse_4_1_4(order : int) -> Array:
	assert(order >= 2)
	if order < 2:
		return []

	# As described in https://en.wikipedia.org/wiki/Tridiagonal_matrix#Inversion, we calculate
	# theta[i] and phi[i] using recurrent relationships and then from those values
	# we can calculate all elements in the inverse. For the "1 4 1" matrix it is greatly
	# simplified bacause a[i] forall i = 4 and b[i], c[i] forall i = 1.

	# theta[0] = 1, theta[1] = 4, theta[i] = 4 * theta[i-1] - theta[i-2]
	var theta : Array[int] = [ 1, 4 ]
	for i in range(2, order + 2):
		theta.append(4 * theta[i - 1] - theta[i - 2])

	# phi, for "1 4 1" matrix phi = reverse(theta)
	var phi := theta.duplicate()
	phi.reverse()

	var ret : Array = []

	# Create the inverse, the formulas from the above reference use 1-based 'i' and 'j' for
	# row and column index, respectively... the same is done here.
	for r in range(order):
		var i : int = r + 1
		var row : Array[int] = []
		for c in range(order):
			var j : int = c + 1
			if i < j:
				var s : int = -1 if ((i + j) % 2) == 1 else 1
				row.append(s * theta[i - 1] * phi[j + 1])
			elif i > j:
				var s : int = -1 if ((i + j) % 2) == 1 else 1
				row.append(s * theta[j - 1] * phi[i + 1])
			else:
				row.append(theta[i - 1] * phi[j + 1])
		ret.append(row)

	ret.append(theta[order])
	return ret
