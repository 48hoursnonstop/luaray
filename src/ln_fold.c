#include "ln_fold.h"
#include <stdio.h>
#include <string.h>

/* NumPy 2.5.5 generate_umath.py and ufunc_object.c distinguish a
 * reorderable operation with no identity (fmin/fmax) from an ordered one. */
#define ORDERED(op, name) [LN_REDUCE_##op] = {name, LN_REDUCE_##op, LN_NO_IDENTITY, 0}
static const ln_fold_spec specs[LN_REDUCE_COUNT] = {
    ORDERED(SUBTRACT, "subtract"),
    ORDERED(TRUE_DIVIDE, "true_divide"),
    ORDERED(FLOOR_DIVIDE, "floor_divide"),
    ORDERED(REMAINDER, "remainder"),
    ORDERED(FMOD, "fmod"),
    ORDERED(POWER, "power"),
    ORDERED(FLOAT_POWER, "float_power"),
    ORDERED(LEFT_SHIFT, "left_shift"),
    ORDERED(RIGHT_SHIFT, "right_shift"),
    ORDERED(COPYSIGN, "copysign"),
    ORDERED(ARCTAN2, "arctan2"),
    ORDERED(HEAVISIDE, "heaviside"),
    ORDERED(NEXTAFTER, "nextafter"),
    ORDERED(EQUAL, "equal"),
    ORDERED(NOT_EQUAL, "not_equal"),
    ORDERED(LESS, "less"),
    ORDERED(LESS_EQUAL, "less_equal"),
    ORDERED(GREATER, "greater"),
    ORDERED(GREATER_EQUAL, "greater_equal"),
    ORDERED(LDEXP, "ldexp"),
    [LN_REDUCE_FMIN] = {"fmin", LN_REDUCE_FMIN, LN_NO_IDENTITY, 1},
    [LN_REDUCE_FMAX] = {"fmax", LN_REDUCE_FMAX, LN_NO_IDENTITY, 1},
    [LN_REDUCE_HYPOT] = {"hypot", LN_REDUCE_HYPOT, LN_ZERO_IDENTITY, 1},
    [LN_REDUCE_LOGADDEXP] = {"logaddexp", LN_REDUCE_LOGADDEXP, LN_NEG_INF_IDENTITY, 1},
    [LN_REDUCE_LOGADDEXP2] = {"logaddexp2", LN_REDUCE_LOGADDEXP2, LN_NEG_INF_IDENTITY, 1},
};
#undef ORDERED

const ln_fold_spec *ln_fold_spec_for(ln_reduce_op op)
{
    return (unsigned)op < LN_REDUCE_COUNT && specs[op].name ? &specs[op] : NULL;
}

const ln_fold_spec *ln_fold_by_name(const char *name)
{
    for (int i = 0; i < LN_REDUCE_COUNT; ++i)
        if (specs[i].name && !strcmp(name, specs[i].name)) return &specs[i];
    return NULL;
}

static int unsupported(const ln_fold_spec *spec, ln_error *err)
{
    if (err) {
        err->kind = LN_ERROR_TYPE;
        snprintf(err->message, sizeof err->message,
                 "%s has no compatible reduction loop for these dtypes", spec->name);
    }
    return -1;
}

/* Resolve the accumulator and incoming value together. The output becomes
 * the next accumulator, so the first and last descriptors must agree. */
int ln_fold_resolve(const ln_fold_spec *spec, const ln_array *input,
                    const ln_dtype *requested, const ln_dtype *out,
                    ln_ufunc_resolution *plan, ln_error *err)
{
    const ln_ufunc *u = ln_ufunc_by_name(spec->name);
    const ln_dtype *src = input->descr;
    int extrema = spec->op == LN_REDUCE_FMIN || spec->op == LN_REDUCE_FMAX;
    if (!u || (!extrema && !strchr("biufc", src->kind)) ||
            (extrema && !strchr("biufcmM", src->kind)))
        return unsupported(spec, err);

    /* The exponent loop takes native int or int64. long long can be a
     * distinct class from the equally wide long used by that loop. */
    ln_array operand = *input;
    if (spec->op == LN_REDUCE_LDEXP && src->type_num == LN_LONGLONG &&
            sizeof(long) == sizeof(long long)) {
        operand.descr = src = ln_dtype_by_num(LN_LONG);
    }
    ln_array accumulator = operand;
    if (out && !extrema) accumulator.descr = out;
    ln_ufunc_operand args[] = {
        {.kind = LN_UFUNC_OPERAND_ARRAY, .array = &accumulator},
        {.kind = LN_UFUNC_OPERAND_ARRAY, .array = &operand}
    };
    if (requested) {
        /* dtype selects the computation loop. Inputs are cast into it.
         * ldexp keeps an integer exponent even for a floating accumulator. */
        if (!strchr("biufc", requested->kind)) return unsupported(spec, err);
        if (requested->kind == 'b' && (spec->op == LN_REDUCE_FLOOR_DIVIDE ||
                spec->op == LN_REDUCE_REMAINDER || spec->op == LN_REDUCE_POWER))
            return unsupported(spec, err);
        for (size_t i = 0; i < u->nloops; ++i) {
            const ln_ufunc_loop *m = &u->loops[i];
            if (m->classes[0] != requested->cls || m->classes[2] != requested->cls)
                continue;
            const ln_dtype *rhs = ln_dtype_default_descr(m->classes[1]);
            if (spec->op == LN_REDUCE_LDEXP) {
                if (!ln_dtype_can_cast(src, rhs, LN_SAFE_CASTING)) continue;
            } else if (rhs->cls != requested->cls) continue;
            *plan = (ln_ufunc_resolution){m, {requested, rhs, requested}};
            return 0;
        }
        return unsupported(spec, err);
    }
    if (ln_ufunc_resolve_types(u, args, NULL, plan, err) < 0) return -1;
    if (plan->descrs[0]->cls != plan->descrs[2]->cls || plan->method->resolve_loop_data)
        return unsupported(spec, err);
    return 0;
}
