/*
 * This source file is part of BetterModel.
 * Copyright (c) 2025 toxicity188
 * Licensed under the MIT License.
 * See LICENSE.md file for full license text.
 */

package kr.toxicity.model.api.util.interpolator;

import com.google.gson.annotations.SerializedName;
import kr.toxicity.model.api.animation.keyframe.KeyframePoint;
import kr.toxicity.model.api.animation.keyframe.KeyframeVector;

import java.util.List;

import static kr.toxicity.model.api.util.InterpolationUtil.*;

/**
 * Defines how a keyframe supplies vector values until the next keyframe.
 * The starting point selects the mode. The ending point supplies the index
 * passed to {@link #interpolate(List, int, float)}.
 * <pre>{@code
 * var mode = points.getFirst().interpolator();
 * var sample = mode.interpolate(points, 1, 0.5F);
 * }</pre>
 */
public enum VectorInterpolator {
    /**
     * Blends each component linearly using the fraction of elapsed segment time.
     * Equal endpoint times give a fraction of zero.
     */
    @SerializedName("linear")
    LINEAR {
        @Override
        public KeyframeVector interpolate(List<KeyframePoint> points, int p2Index, float second) {
            var p1 = p2Index > 0 ? points.get(p2Index - 1) : points.getFirst();
            var p2 = points.get(p2Index);
            var startSecond = p1.second();
            var endSecond = p2.second();
            var a = alpha(startSecond, endSecond, second);

            return KeyframeVector.operate(
                p1.vector(lerp(startSecond, endSecond, a)),
                p2.vector(),
                (a1, a2) -> lerp(a1, a2, a)
            );
        }
    },
    /**
     * Interpolates each component along a uniform Catmull–Rom spline using four points.
     * The points immediately before and after the segment shape its endpoint tangents.
     * Neighbor indices wrap around the list at either end.
     */
    @SerializedName("catmullrom")
    CATMULLROM {
        @Override
        public KeyframeVector interpolate(List<KeyframePoint> points, int p2Index, float second) {
            return interpolate(points, p2Index, second, false);
        }

        @Override
        public KeyframeVector interpolate(List<KeyframePoint> points, int p2Index, float second, boolean loop) {
            if (p2Index == 0) return points.getFirst().vector(second);
            var size = points.size();
            var wrap = loop && size >= 3;
            var p1 = points.get(p2Index - 1);
            var p2 = points.get(p2Index);
            // At the ends, repeat the endpoint unless the animation loops
            var p0 = p2Index >= 2 ? points.get(p2Index - 2) : wrap ? points.get(size - 2) : p1;
            var p3 = p2Index + 1 < size ? points.get(p2Index + 1) : wrap ? points.get(1) : p2;

            var startSecond = p1.second();
            var endSecond = p2.second();
            var a = alpha(startSecond, endSecond, second);

            return KeyframeVector.operate(
                p0.vector(),
                p1.vector(lerp(startSecond, endSecond, a)),
                p2.vector(),
                p3.vector(),
                (a0, a1, a2, a3) -> catmull_rom(a0, a1, a2, a3, a)
            );
        }
    },
    /**
     * Interpolates each axis along a cubic Bézier curve.
     * {@link #interpolate(List, int, float)} solves the time curve once per axis
     * when building the sample. The returned vector reuses those parameters
     * when evaluating dynamic values at runtime, avoiding repeated Newton–Raphson iterations.
     */
    @SerializedName("bezier")
    BEZIER {
        @Override
        public KeyframeVector interpolate(List<KeyframePoint> points, int p2Index, float second) {
            var p1 = p2Index > 0 ? points.get(p2Index - 1) : points.getFirst();
            var p2 = points.get(p2Index);

            var startSecond = p1.second();
            var endSecond = p2.second();
            var a = alpha(startSecond, endSecond, second);

            var p1b = p1.bezier();
            var p2b = p2.bezier();

            var gap = endSecond - startSecond;

            float xrt = handle(p1b.x().rightTime(), gap, 0, gap), xrv = p1b.x().rightValue(), xlt = handle(p2b.x().leftTime(), gap, -gap, 0), xlv = p2b.x().leftValue();
            float yrt = handle(p1b.y().rightTime(), gap, 0, gap), yrv = p1b.y().rightValue(), ylt = handle(p2b.y().leftTime(), gap, -gap, 0), ylv = p2b.y().leftValue();
            float zrt = handle(p1b.z().rightTime(), gap, 0, gap), zrv = p1b.z().rightValue(), zlt = handle(p2b.z().leftTime(), gap, -gap, 0), zlv = p2b.z().leftValue();

            float xBezierTime = bezierTime(a, xrt, xlt), yBezierTime = bezierTime(a, yrt, ylt), zBezierTime = bezierTime(a, zrt, zlt);

            return KeyframeVector.operate(
                p1.vector(lerp(startSecond, endSecond, a)),
                p2.vector(),
                (x1, x2) -> bezier(x1, x2, xrv, xlv, xBezierTime),
                (y1, y2) -> bezier(y1, y2, yrv, ylv, yBezierTime),
                (z1, z2) -> bezier(z1, z2, zrv, zlv, zBezierTime)
            );
        }
    },
    /**
     * Samples the starting point at the requested time without blending toward the
     * ending point. Time-dependent expressions can still change during the segment.
     */
    @SerializedName("step")
    STEP {
        @Override
        public KeyframeVector interpolate(List<KeyframePoint> points, int p2Index, float second) {
            return (p2Index > 0 ? points.get(p2Index - 1) : points.getFirst()).vector(second);
        }

        @Override
        public boolean isContinuous() {
            return false;
        }
    }
    ;

    /**
     * Builds a vector for the segment ending at {@code points.get(p2Index)}.
     * The preceding point starts the segment. At index zero, {@link #CATMULLROM}
     * wraps to the last point and the other modes use the first point as the start.
     * <p>
     * For a full track, {@link kr.toxicity.model.api.util.InterpolationUtil#interpolatorFor(List)}
     * selects the segment and handles exact keyframe times directly.
     * <pre>{@code
     * var sample = VectorInterpolator.LINEAR.interpolate(points, 1, 0.5F);
     * }</pre>
     *
     * @param points a nonempty list of keyframe points in time order
     * @param p2Index the zero-based index of the ending point
     * @param second the absolute sample time in seconds on the animation timeline
     * @return a vector whose dynamic components are evaluated during playback
     */
    public abstract KeyframeVector interpolate(List<KeyframePoint> points, int p2Index, float second);

    /**
     * Indicates whether this mode blends values between adjacent keyframes.
     * <pre>{@code
     * boolean continuous = VectorInterpolator.STEP.isContinuous(); // false
     * }</pre>
     *
     * @return {@code false} for {@link #STEP}, otherwise {@code true}
     */
    public KeyframeVector interpolate(List<KeyframePoint> points, int p2Index, float second, boolean loop) {
        return interpolate(points, p2Index, second);
    }

    public static VectorInterpolator between(VectorInterpolator before, VectorInterpolator after) {
        if (before == STEP) return STEP;
        if (before == LINEAR && (after == LINEAR || after == STEP)) return LINEAR;
        if (before == CATMULLROM || after == CATMULLROM) return CATMULLROM;
        return before == BEZIER || after == BEZIER ? BEZIER : LINEAR;
    }

    // Blockbench stores handle times in seconds; the solver needs a fraction of the segment
    private static float handle(float seconds, float gap, float min, float max) {
        return gap <= 0 ? 0 : Math.clamp(seconds, min, max) / gap;
    }

    public boolean isContinuous() {
        return true;
    }
}
