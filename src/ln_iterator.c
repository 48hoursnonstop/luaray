#include "ln_iterator.h"
#include "ln_dtype_info.h"
#include "ln_mapping.h"
#include "ln_order.h"
#include "ln_string.h"
#include "ln_write.h"

#include <stdio.h>
#include <string.h>

/* NumPy 2.5.5: nditer_constr.c (axis ordering and operand flags)
 * and nditer_api.c (axis coalescing and indexed traversal). */
__extension__ typedef __int128 ln_iter_wide;

static int iterator_error(ln_error *err,const char *message)
{
    if(err)snprintf(err->message,sizeof err->message,"%s",message);
    return -1;
}

void ln_iterator_destroy(ln_iterator *iter)
{
    for(int i=0;i<iter->count;i++) {
        ln_array_free(iter->operands[i]);
        iter->operands[i]=NULL;
    }
    iter->count=0;
}

static int prepare_operand(ln_iterator *iter,int index,const ln_array *operand,
                           unsigned permissions,const int *axes,ln_error *err)
{
    unsigned access=permissions & (LN_ITER_READONLY|LN_ITER_READWRITE|LN_ITER_WRITEONLY);
    if(access!=LN_ITER_READONLY && access!=LN_ITER_READWRITE && access!=LN_ITER_WRITEONLY)
        return iterator_error(err,"each iterator operand requires exactly one access mode");
    int writable=access!=LN_ITER_READONLY;
    if(permissions & LN_ITER_WRITEMASKED) {
        if(!writable || (permissions & LN_ITER_ARRAYMASK))
            return iterator_error(err,"writemasked requires a separate writable operand");
        iter->writemasked[index]=1;
    }
    if(permissions & LN_ITER_ARRAYMASK) {
        if(iter->mask_operand>=0 || !operand)
            return iterator_error(err,"provide exactly one existing arraymask operand");
        iter->mask_operand=index;
    }
    if(writable && (permissions & (LN_ITER_COPY|LN_ITER_UPDATEIFCOPY))==LN_ITER_COPY)
        return iterator_error(err,"copy requires a readonly operand; writable copies require updateifcopy");
    if(!operand && (!(permissions & LN_ITER_ALLOCATE) || !writable))
        return iterator_error(err,"missing iterator operand requires allocation and write access");
    if(operand && writable && !(operand->flags & LN_ARRAY_WRITEABLE))
        return iterator_error(err,"writable iterator operand requires a writable array");
    iter->readonly[index]=!writable;
    iter->contiguous[index]=(permissions & LN_ITER_CONTIG)!=0;
    iter->writeonly[index]=access==LN_ITER_WRITEONLY;
    if(operand && !axes && (permissions & LN_ITER_NO_BROADCAST) && operand->nd!=iter->nd)
        return iterator_error(err,"iterator operand may not broadcast");
    int repeated=0,distinct=0;
    for(int axis=0;axis<iter->nd;axis++) {
        int local_axis=axes?axes[axis]:operand?axis+operand->nd-iter->nd:axis;
        if(!operand && local_axis>=0) {
            distinct|=iter->shape[axis]>1;
            continue;
        }
        ln_intp length=local_axis<0?1:operand->dimensions[local_axis];
        if(length!=iter->shape[axis]) {
            if((permissions & LN_ITER_NO_BROADCAST) && (!axes || local_axis>=0))
                return iterator_error(err,"iterator operand may not broadcast");
            if(writable && (!(iter->flags & LN_ITER_REDUCE_OK) || access==LN_ITER_WRITEONLY))
                return iterator_error(err,"broadcast writable operands require readwrite and reduce_ok");
        }
        if(length!=1)iter->strides[index][axis]=operand->strides[local_axis];
        if(iter->shape[axis]>1) {
            repeated|=iter->strides[index][axis]==0;
            distinct|=iter->strides[index][axis]!=0;
        }
    }
    if(writable && (iter->flags & LN_ITER_BUFFERED) && repeated) {
        if(distinct)return iterator_error(err,"buffered reductions require a single accumulator cell");
        if(access!=LN_ITER_READWRITE || !(iter->flags & LN_ITER_REDUCE_OK))
            return iterator_error(err,"buffered reductions require readwrite and reduce_ok");
        iter->scalar_reduction[index]=1;
    }
    if(!operand)return 0;
    ln_array *view=ln_array_view(operand,operand->nd,operand->dimensions,operand->strides,operand->data,err);
    if(!view)return -1;
    if(!writable) {
        view->flags&=~LN_ARRAY_WRITEABLE;
        view->flags|=LN_ARRAY_READONLY_VIEW;
    }
    iter->operands[index]=view;
    iter->dtypes[index]=operand->descr;
    return 0;
}

static int plan_axes(ln_iterator *iter,const ln_array *const *operands,char order,
                     int allocating,ln_error *err)
{
    if(order=='A') {
        order='F';
        for(int i=0;i<iter->count;i++) {
            if(operands[i] && !(operands[i]->flags & LN_ARRAY_F_CONTIGUOUS)) {order='C';break;}
        }
    }
    if(order=='K') {
        const ln_intp *rows[LN_ITER_MAX_OPERANDS];
        for(int i=0;i<iter->count;i++)rows[i]=iter->strides[i];
        if(ln_keeporder_axes(iter->nd,iter->count,rows,iter->axes,err)<0)return -1;
        for(int axis=0;!allocating && axis<iter->nd;axis++) {
            int negative=0,positive=0;
            for(int i=0;i<iter->count;i++) {
                ln_intp stride=iter->strides[i][axis];
                negative|=stride<0;
                positive|=stride>0;
            }
            iter->reversed[axis]=negative && !positive;
        }
    } else {
        for(int i=0;i<iter->nd;i++)iter->axes[i]=order=='F'?i:iter->nd-1-i;
    }
    return 0;
}

static int infer_shape(ln_iterator *iter,const ln_array *const *operands,
                       const ln_iterator_request *request,ln_error *err)
{
    iter->nd=request->nd;
    if(iter->nd<0) {
        iter->nd=0;
        for(int i=0;i<iter->count;i++)
            if(operands[i] && operands[i]->nd>iter->nd)iter->nd=operands[i]->nd;
    }
    for(int d=0;d<iter->nd;d++) {
        ln_intp requested=request->shape?request->shape[d]:-1;
        iter->shape[d]=requested<0?1:requested;
    }
    for(int i=0;i<iter->count;i++) {
        const ln_array *op=operands[i];
        const int *axes=request->axes?request->axes[i]:NULL;
        if(!axes && op && op->nd>iter->nd)
            return iterator_error(err,"operand rank exceeds the selected iterator rank");
        uint64_t mapped=0;
        for(int d=0;d<iter->nd;d++) {
            int axis=axes?axes[d]:op?d+op->nd-iter->nd:d;
            if(axis<0)continue;
            if(axis>=(op?op->nd:iter->nd))return iterator_error(err,"operand axis out of range");
            uint64_t bit=UINT64_C(1)<<axis;
            if(mapped & bit)return iterator_error(err,"operand axis appears twice");
            mapped|=bit;
            if(!op)continue;
            ln_intp length=op->dimensions[axis];
            if(length!=1 && length!=iter->shape[d]) {
                if(iter->shape[d]!=1 || (request->shape && request->shape[d]>=0))
                    return iterator_error(err,"operands cannot broadcast to the iterator shape");
                iter->shape[d]=length;
            }
        }
    }
    iter->size=1;
    for(int d=0;d<iter->nd;d++) {
        if(ln_mul_sizes_with_overflow(&iter->size,iter->size,iter->shape[d]))
            return iterator_error(err,"iterator shape size exceeds the native range");
    }
    return 0;
}

static int allocate_operand(ln_iterator *iter,int operand,const int *axes,
                            const ln_dtype *dtype,ln_error *err)
{
    if(!dtype)return iterator_error(err,"missing dtype for allocated operand");
    ln_intp shape[LN_MAXDIMS],strides[LN_MAXDIMS];
    int nd=0,highest=-1;
    for(int d=0;d<iter->nd;d++) {
        int axis=axes?axes[d]:d;
        if(axis<0)continue;
        shape[axis]=iter->shape[d];
        nd++;
        if(axis>highest)highest=axis;
    }
    if(highest+1!=nd)return iterator_error(err,"allocated operand axes must be contiguous");
    const ln_dtype *storage_dtype=dtype;
    /* The output constructor finalizes unsized text to one character. The
     * iterator's descriptor and layout still use the requested zero width. */
    if(!dtype->elsize && ln_string_is_dtype(dtype)) {
        storage_dtype=ln_string_make_dtype(dtype->kind=='U',1,dtype->byteorder,err);
        if(!storage_dtype)return -1;
    }
    ln_array *out=ln_array_new(nd,shape,storage_dtype,0,0,err);
    if(!out)return -1;
    iter->operands[operand]=out;
    iter->dtypes[operand]=dtype;
    ln_intp stride=(ln_intp)dtype->elsize;
    int empty=ln_array_size(out)==0;
    for(int step=0;step<iter->nd;step++) {
        int d=iter->axes[step],axis=axes?axes[d]:d;
        if(axis<0)continue;
        strides[axis]=empty?0:stride;
        if(!empty)stride*=shape[axis];
        if(shape[axis]!=1)iter->strides[operand][d]=strides[axis];
    }
    if(nd)memcpy(out->strides,strides,(size_t)nd*sizeof *strides);
    ln_update_contiguous_flags(out);
    return 0;
}

static int prepare_conversion(ln_iterator *iter,int index,const ln_array *input,
                              unsigned permissions,const int *axes,const ln_dtype *target,
                              ln_casting casting,int force_copy,ln_error *err)
{
    if(!target)target=input->descr;
    if(!target->elsize && ln_string_is_dtype(target) &&
            !ln_dtype_equivalent(input->descr,target)) {
        size_t width=ln_legacy_string_width_for_dtype(input->descr);
        target=ln_string_make_dtype(target->kind=='U',width?width:1,target->byteorder,err);
        if(!target)return -1;
    }
    int dtype_change=!ln_dtype_equivalent(input->descr,target);
    int misaligned=(permissions & LN_ITER_ALIGNED) && !(input->flags & LN_ARRAY_ALIGNED);
    if(!dtype_change && !misaligned && !force_copy) {
        iter->dtypes[index]=target;
        return 0;
    }
    int writable=!iter->readonly[index];
    int read=!(permissions & LN_ITER_WRITEONLY);
    if(writable && !(permissions & LN_ITER_UPDATEIFCOPY) && !force_copy &&
            !(iter->flags & LN_ITER_BUFFERED))
        return iterator_error(err,"writable iterator conversion requires updateifcopy or buffering");
    if(read && !ln_dtype_can_cast(input->descr,target,casting))
        return iterator_error(err,"iterator operand cannot be cast under the selected rule");
    if(writable && (!ln_dtype_can_cast(target,input->descr,casting) ||
            ln_dtype_validate_transfer(target,input->descr,err)<0))
        return iterator_error(err,"iterator result cannot be written back under the selected rule");
    if((input->nd || writable) && !(permissions & (LN_ITER_COPY|LN_ITER_UPDATEIFCOPY)) && !force_copy) {
        if(!(iter->flags & LN_ITER_BUFFERED))
            return iterator_error(err,"iterator conversion requires copy permission or buffering");
        if(read && ln_dtype_validate_transfer(input->descr,target,err)<0)return -1;
        iter->dtypes[index]=target;
        iter->deferred[index]=1;
        return 0;
    }
    ln_array *temp=ln_array_new(input->nd,input->dimensions,target,0,0,err);
    if(!temp)return -1;
    /* Omitted axes are packed most tightly, in their logical C order. The
     * remaining axes follow the iterator's chosen order. */
    ln_intp stride=(ln_intp)target->elsize;
    int used[LN_MAXDIMS]={0},empty=ln_array_size(temp)==0;
    for(int d=0;d<iter->nd;d++) {
        int axis=axes?axes[d]:d+input->nd-iter->nd;
        if(axis>=0)used[axis]=1;
    }
    for(int axis=temp->nd-1;axis>=0;axis--)if(!used[axis]) {
        temp->strides[axis]=empty?0:stride;
        if(!empty)stride*=temp->dimensions[axis];
    }
    for(int step=0;step<iter->nd;step++) {
        int d=iter->axes[step],axis=axes?axes[d]:d+input->nd-iter->nd;
        if(axis<0)continue;
        temp->strides[axis]=empty?0:stride;
        if(!empty)stride*=temp->dimensions[axis];
        if(temp->dimensions[axis]!=1)iter->strides[index][d]=temp->strides[axis];
    }
    ln_update_contiguous_flags(temp);
    if(read && ln_array_copyto(temp,input,NULL,1,casting,err)<0) {
        ln_array_free(temp);
        return -1;
    }
    ln_array_free(iter->operands[index]);
    iter->operands[index]=temp;
    iter->dtypes[index]=target;
    iter->writeback[index]=writable;
    return 0;
}

static uintmax_t stride_magnitude(ln_intp stride)
{
    return stride<0?(uintmax_t)(-(stride+1))+1:(uintmax_t)stride;
}

static uintmax_t stride_gcd(uintmax_t a,uintmax_t b)
{
    while(b) {
        uintmax_t remainder=a%b;
        a=b;b=remainder;
    }
    return a;
}

/* A stride lattice can prove disjointness even when byte bounds overlap.
 * The unresolved cases conservatively copy the writable operand. */
static int iterator_operands_overlap(const ln_array *a,const ln_array *b)
{
    if(!ln_arrays_may_overlap(a,b))return 0;
    uintmax_t period=0;
    const ln_array *ops[]={a,b};
    for(int i=0;i<2;i++) {
        const ln_array *op=ops[i];
        for(int d=0;d<op->nd;d++)if(op->dimensions[d]>1)
            period=stride_gcd(period,stride_magnitude(op->strides[d]));
    }
    if(!period)return 1;
    ln_iter_wide delta=(ln_iter_wide)(uintptr_t)a->data-(uintptr_t)b->data;
    ln_iter_wide remainder=delta%period;
    uintmax_t residue=(uintmax_t)(remainder<0?remainder+period:remainder);
    return residue<b->descr->elsize || period-residue<a->descr->elsize;
}

static int same_disjoint_cells(const ln_array *a,const ln_array *b)
{
    if(a->data!=b->data || a->descr!=b->descr || a->nd!=b->nd)return 0;
    int axes[LN_MAXDIMS],count=0;
    for(int d=0;d<a->nd;d++) {
        if(a->dimensions[d]!=b->dimensions[d] || a->strides[d]!=b->strides[d])return 0;
        if(a->dimensions[d]>1) {
            uintmax_t stride=stride_magnitude(a->strides[d]);
            int position=count++;
            while(position>0 && stride<stride_magnitude(a->strides[axes[position-1]])) {
                axes[position]=axes[position-1];
                position--;
            }
            axes[position]=d;
        }
    }
    ln_iter_wide span=a->descr->elsize;
    for(int i=0;i<count;i++) {
        int d=axes[i];
        uintmax_t stride=stride_magnitude(a->strides[d]);
        if((ln_iter_wide)stride<span)return 0;
        span+=(ln_iter_wide)stride*(a->dimensions[d]-1);
    }
    return 1;
}

static void plan_overlap(int count,const ln_array *const *ops,
                          const unsigned *permissions,int *force_copy)
{
    for(int out=0;out<count;out++) {
        if(!ops[out] || !(permissions[out] & (LN_ITER_READWRITE|LN_ITER_WRITEONLY)))continue;
        for(int in=0;in<count;in++) {
            if(out==in || !ops[in] || force_copy[in] || (permissions[in] & LN_ITER_WRITEONLY))
                continue;
            if((permissions[out] & permissions[in] & LN_ITER_OVERLAP_ASSUME_ELEMENTWISE) &&
                    same_disjoint_cells(ops[out],ops[in]))continue;
            if(iterator_operands_overlap(ops[out],ops[in])) {
                force_copy[out]=1;
                break;
            }
        }
    }
}

static int can_coalesce(ln_iter_wide a,ln_intp n,ln_iter_wide b,ln_intp m)
{
    return (n==1 && a==0) || (m==1 && b==0) || a*n==b;
}

static void plan_loops(ln_iterator *iter)
{
    iter->loop_nd=0;
    memset(iter->inner_stride,0,sizeof iter->inner_stride);
    if(!iter->nd)return;
    ln_intp flat_strides[LN_MAXDIMS]={0};
    unsigned index=iter->flags & (LN_ITER_C_INDEX|LN_ITER_F_INDEX);
    if(index && iter->size!=1) {
        ln_intp step=1;
        for(int i=0;i<iter->nd;i++) {
            int axis=index==LN_ITER_F_INDEX?i:iter->nd-1-i;
            if(iter->shape[axis]!=1)flat_strides[axis]=iter->reversed[axis]?-step:step;
            if(ln_mul_sizes_with_overflow(&step,step,iter->shape[axis]))step=0;
        }
    }
    /* Use wide strides for planning. Only the stride of an actual external
     * loop with more than one element has to fit in a signed pointer width. */
    ln_iter_wide previous[LN_ITER_MAX_OPERANDS+1]={0};
    for(int step=0;step<iter->nd;step++) {
        int axis=iter->axes[step];
        ln_intp length=iter->shape[axis];
        ln_iter_wide strides[LN_ITER_MAX_OPERANDS+1];
        for(int i=0;i<iter->count;i++) {
            ln_iter_wide stride=iter->strides[i][axis];
            strides[i]=iter->reversed[axis]?-stride:stride;
        }
        int stride_count=iter->count+(index!=0);
        if(index)strides[iter->count]=flat_strides[axis];
        int merge=iter->loop_nd>0 && !(iter->flags & LN_ITER_MULTI_INDEX) &&
            !(index && iter->size==1);
        ln_intp merged=0;
        if(merge) {
            ln_intp inner=iter->loop_shape[iter->loop_nd-1];
            merge=!ln_mul_sizes_with_overflow(&merged,inner,length);
            for(int i=0;merge && i<stride_count;i++)
                merge=can_coalesce(previous[i],inner,strides[i],length);
        }
        if(merge) {
            if(iter->loop_shape[iter->loop_nd-1]==1)
                iter->loop_axis[iter->loop_nd-1]=axis;
            iter->loop_shape[iter->loop_nd-1]=merged;
            for(int i=0;i<stride_count;i++)if(!previous[i])previous[i]=strides[i];
        } else {
            iter->loop_shape[iter->loop_nd]=length;
            iter->loop_axis[iter->loop_nd++]=axis;
            memcpy(previous,strides,(size_t)stride_count*sizeof *strides);
        }
        if(iter->loop_nd==1)for(int i=0;i<iter->count;i++)iter->inner_stride[i]=(ln_intp)previous[i];
    }
}

/* Prefer a larger chunk when its useful elements grow at least as quickly
 * as the number of transfers. This follows NumPy's buffering cost model. */
static void plan_buffers(ln_iterator *iter)
{
    if(!(iter->flags & LN_ITER_BUFFERED) || !iter->size)return;
    ln_intp span=iter->loop_nd?iter->loop_shape[0]:1;
    ln_intp best_span=span,core=1;
    int best_dim=0,cost=1,single[LN_ITER_MAX_OPERANDS];
    int grow=!!(iter->flags & LN_ITER_GROW_INNER);
    for(int i=0;i<iter->count;i++) {
        single[i]=1;
        cost+=iter->deferred[i];
    }
    int best_cost=cost;
    for(int dim=1;dim<iter->loop_nd;dim++) {
        if(span>=iter->buffer_size && (cost>1 || !grow))break;
        int axis=iter->loop_axis[dim];
        for(int i=0;i<iter->count;i++)if(single[i]==dim) {
            ln_iter_wide stride=iter->strides[i][axis];
            if(iter->reversed[axis])stride=-stride;
            if((ln_iter_wide)iter->inner_stride[i]*span==stride)single[i]++;
            else cost+=!iter->deferred[i];
        }
        ln_intp inner=span;
        span*=iter->loop_shape[dim];
        ln_intp usable=span;
        if(usable>iter->buffer_size && (cost>1 || !grow))usable=iter->buffer_size;
        if(cost*(double)best_span<=best_cost*(double)usable) {
            best_dim=dim;
            best_span=span;
            best_cost=cost;
            core=inner;
        }
    }
    for(int i=0;i<iter->count;i++) {
        iter->buffered[i]=iter->deferred[i] || single[i]<=best_dim;
        int allow_zero=!iter->contiguous[i] || !iter->readonly[i];
        iter->buffer_repeated[i]=allow_zero && single[i]>best_dim && iter->inner_stride[i]==0;
    }
    iter->buffer_core=core;
    iter->buffer_span=best_span;
    iter->buffer_capacity=best_span;
    if(best_span>iter->buffer_size && (best_cost>1 || !grow))
        iter->buffer_capacity=core*(iter->buffer_size/core);
}

static int validate_buffer_mask(const ln_iterator *iter,ln_error *err)
{
    if(iter->mask_operand<0 || !(iter->flags & LN_ITER_BUFFERED))return 0;
    int mask=iter->mask_operand;
    const ln_dtype *source=iter->operands[mask]->descr,*effective=iter->dtypes[mask];
    for(int i=0;i<iter->count;i++)if(iter->writemasked[i]) {
        if((iter->buffered[i] || iter->deferred[i]) &&
                ((source->type_num!=LN_BOOL && source->type_num!=LN_UBYTE) ||
                 (effective->type_num!=LN_BOOL && effective->type_num!=LN_UBYTE)))
            return iterator_error(err,"masked buffer writes require a bool or uint8 mask");
        if(iter->scalar_reduction[i])for(int d=0;d<iter->nd;d++)
            if(iter->shape[d]>1 && iter->strides[mask][d])
                return iterator_error(err,"a scalar accumulator requires one mask value");
    }
    return 0;
}

int ln_iterator_remove_multi_index(ln_iterator *iter,ln_error *err)
{
    if(!(iter->flags & LN_ITER_MULTI_INDEX))return 0;
    iter->flags&=~LN_ITER_MULTI_INDEX;
    plan_loops(iter);
    plan_buffers(iter);
    return validate_buffer_mask(iter,err);
}

int ln_iterator_remove_axis(ln_iterator *iter,int axis,ln_error *err)
{
    unsigned incompatible=LN_ITER_C_INDEX|LN_ITER_F_INDEX|LN_ITER_BUFFERED;
    if(!(iter->flags & LN_ITER_MULTI_INDEX) || (iter->flags & incompatible))
        return iterator_error(err,"axis removal requires an unbuffered iterator with only multi_index tracking");
    if(axis<0 || axis>=iter->nd)return iterator_error(err,"iterator axis is out of bounds");
    if(!iter->shape[axis])return iterator_error(err,"cannot fix an empty axis at its origin");

    ln_intp size=1;
    for(int d=0;d<iter->nd;d++)if(d!=axis &&
            ln_mul_sizes_with_overflow(&size,size,iter->shape[d]))
        return iterator_error(err,"remaining iterator shape exceeds the native range");
    int used=0;
    for(int d=0;d<iter->nd;d++) {
        int current=iter->axes[d];
        if(current!=axis)iter->axes[used++]=current-(current>axis);
    }
    for(int d=axis;d<iter->nd-1;d++) {
        iter->shape[d]=iter->shape[d+1];
        iter->reversed[d]=iter->reversed[d+1];
        for(int i=0;i<iter->count;i++)iter->strides[i][d]=iter->strides[i][d+1];
    }
    iter->nd--;
    iter->size=size;
    plan_loops(iter);
    return 0;
}

int ln_iterator_initialize(ln_iterator *iter,int count,const ln_array *const *operands,
                           const unsigned *permissions,const ln_iterator_request *request,
                           ln_error *err)
{
    if(count<1 || count>LN_ITER_MAX_OPERANDS || !operands || !permissions || !request)
        return iterator_error(err,"invalid iterator request");
    char order=request->order;
    unsigned flags=request->flags;
    if(!(flags & LN_ITER_BUFFERED))flags&=~LN_ITER_DELAY_BUFALLOC;
    unsigned indices=flags & (LN_ITER_C_INDEX|LN_ITER_F_INDEX);
    if(!order || !strchr("CAFK",order))return iterator_error(err,"invalid iterator order");
    if(request->nd< -1 || request->nd>LN_MAXDIMS)
        return iterator_error(err,"iterator rank out of range");
    if(indices==(LN_ITER_C_INDEX|LN_ITER_F_INDEX))
        return iterator_error(err,"c_index and f_index cannot be combined");
    if((flags & LN_ITER_EXTERNAL_LOOP) && (indices || (flags & LN_ITER_MULTI_INDEX)))
        return iterator_error(err,"external_loop cannot track indices");
    if((flags & LN_ITER_EXTERNAL_LOOP) && (flags & LN_ITER_RANGED) && !(flags & LN_ITER_BUFFERED))
        return iterator_error(err,"unbuffered ranges cannot use external_loop");
    iter->count=count;
    iter->flags=flags;
    iter->mask_operand=-1;
    iter->buffer_size=request->buffer_size>0?request->buffer_size:8192;
    if(infer_shape(iter,operands,request,err)<0)return -1;
    if(!iter->size && !(flags & LN_ITER_ZEROSIZE_OK))
        return iterator_error(err,"zero-sized iteration requires zerosize_ok");
    int allocating=0,writemasked=0;
    for(int i=0;i<count;i++) {
        if(prepare_operand(iter,i,operands[i],permissions[i],request->axes?request->axes[i]:NULL,err)<0)
            return -1;
        allocating|=operands[i]==NULL;
        writemasked|=iter->writemasked[i];
    }
    if(writemasked!=(iter->mask_operand>=0))
        return iterator_error(err,"arraymask and writemasked must be used together");
    if(plan_axes(iter,operands,order,allocating,err)<0)return -1;
    int force_copy[LN_ITER_MAX_OPERANDS]={0};
    if(flags & LN_ITER_COPY_IF_OVERLAP)plan_overlap(count,operands,permissions,force_copy);
    for(int i=0;i<count;i++) {
        const int *axes=request->axes?request->axes[i]:NULL;
        const ln_dtype *dtype=request->dtypes?request->dtypes[i]:NULL;
        if(!operands[i]) {
            if(allocate_operand(iter,i,axes,dtype,err)<0)return -1;
        } else if(prepare_conversion(iter,i,operands[i],permissions[i],axes,dtype,
                                    request->casting,force_copy[i],err)<0)
            return -1;
    }
    for(int i=0;i<count;i++)if(iter->contiguous[i]) {
        int inner=iter->nd?iter->axes[0]:0;
        ln_iter_wide stride=iter->nd?iter->strides[i][inner]:0;
        if(iter->reversed[inner])stride=-stride;
        if(stride!=(ln_iter_wide)iter->dtypes[i]->elsize) {
            if(!(flags & LN_ITER_BUFFERED))
                return iterator_error(err,"contiguous iterator operand requires buffering");
            iter->deferred[i]=1;
        }
    }
    plan_loops(iter);
    plan_buffers(iter);
    return validate_buffer_mask(iter,err);
}

void ln_iterator_coordinates(const ln_iterator *iter,ln_intp position,ln_intp *coordinates)
{
    for(int step=0;step<iter->nd;step++) {
        int axis=iter->axes[step];
        ln_intp length=iter->shape[axis];
        ln_intp coordinate=position%length;
        coordinates[axis]=iter->reversed[axis]?length-1-coordinate:coordinate;
        position/=length;
    }
}

ln_intp ln_iterator_position(const ln_iterator *iter,const ln_intp *coordinates)
{
    ln_intp position=0;
    for(int step=iter->nd-1;step>=0;step--) {
        int axis=iter->axes[step];
        ln_intp length=iter->shape[axis],coordinate=coordinates[axis];
        position=position*length+(iter->reversed[axis]?length-1-coordinate:coordinate);
    }
    return position;
}

static char *cell_address(const ln_iterator *iter,int operand,const ln_intp *coordinates)
{
    ln_iter_wide offset=0;
    for(int axis=0;axis<iter->nd;axis++)
        offset+=(ln_iter_wide)coordinates[axis]*iter->strides[operand][axis];
    return iter->operands[operand]->data+(ln_intp)offset;
}

static ln_array view_prototype(const ln_iterator *iter,int operand)
{
    ln_array base=*iter->operands[operand];
    base.descr=iter->dtypes[operand];
    if(iter->readonly[operand]) {
        base.flags&=~LN_ARRAY_WRITEABLE;
        base.flags|=LN_ARRAY_READONLY_VIEW;
    }
    return base;
}

ln_array *ln_iterator_view(const ln_iterator *iter,int operand,
                           const ln_intp *coordinates,ln_error *err)
{
    ln_array base=view_prototype(iter,operand);
    char *data=cell_address(iter,operand,coordinates);
    if(iter->flags & LN_ITER_EXTERNAL_LOOP) {
        ln_intp length=iter->loop_nd?iter->loop_shape[0]:1;
        return ln_array_view(&base,1,&length,&iter->inner_stride[operand],data,err);
    }
    return ln_array_view(&base,0,NULL,NULL,data,err);
}

ln_array *ln_iterator_full_view(const ln_iterator *iter,int operand,ln_error *err)
{
    if(iter->flags & LN_ITER_BUFFERED) {
        iterator_error(err,"full views require an unbuffered iterator");
        return NULL;
    }
    ln_intp shape[LN_MAXDIMS],strides[LN_MAXDIMS],coordinates[LN_MAXDIMS]={0};
    if(iter->size)ln_iterator_coordinates(iter,0,coordinates);
    for(int d=0;d<iter->loop_nd;d++) {
        int axis=iter->loop_axis[d],out=iter->loop_nd-1-d;
        shape[out]=iter->loop_shape[d];
        ln_iter_wide stride=iter->strides[operand][axis];
        strides[out]=(ln_intp)(iter->reversed[axis]?-stride:stride);
    }
    ln_array base=view_prototype(iter,operand);
    return ln_array_view(&base,iter->loop_nd,shape,strides,cell_address(iter,operand,coordinates),err);
}

ln_intp ln_iterator_buffer_length(const ln_iterator *iter,ln_intp position,ln_intp stop)
{
    ln_intp offset=position%iter->buffer_core;
    ln_intp length=offset?iter->buffer_core-offset:iter->buffer_span-position%iter->buffer_span;
    if(length>stop-position)length=stop-position;
    if(length>iter->buffer_capacity)length=iter->buffer_capacity;
    return length;
}

static int transfer_chunk(const ln_iterator *iter,int operand,ln_intp position,
                          ln_intp count,ln_array *buffer,int writing,
                          const ln_array *mask,ln_error *err)
{
    ln_intp coordinates[LN_MAXDIMS];
    const ln_dtype *dtype=iter->operands[operand]->descr;
    ln_intp stride=iter->inner_stride[operand];
    ln_intp width=(ln_intp)buffer->descr->elsize;
    ln_intp inner=iter->loop_nd?iter->loop_shape[0]:1;
    for(ln_intp done=0;done<count;) {
        ln_intp run=inner-(position+done)%inner;
        if(run>count-done)run=count-done;
        ln_iterator_coordinates(iter,position+done,coordinates);
        char *data=cell_address(iter,operand,coordinates),*packed=buffer->data+done*width;
        if(mask) {
            ln_intp mask_stride=mask->strides[0];
            const char *scan=mask->data+done*mask_stride;
            for(ln_intp end=0;end<run;) {
                while(end<run && !scan[end*mask_stride])end++;
                ln_intp begin=end;
                while(end<run && scan[end*mask_stride])end++;
                if(end>begin && ln_cast_strided_numeric(packed+begin*width,width,
                        buffer->descr,data+begin*stride,stride,dtype,end-begin,err)<0)
                    return -1;
            }
        } else {
            int status=writing?
                ln_cast_strided_numeric(packed,width,buffer->descr,data,stride,dtype,run,err):
                ln_cast_strided_numeric(data,stride,dtype,packed,width,buffer->descr,run,err);
            if(status<0)return -1;
        }
        done+=run;
    }
    return 0;
}

ln_array *ln_iterator_buffer(const ln_iterator *iter,int operand,
                             ln_intp position,ln_intp length,ln_error *err)
{
    if(!iter->buffered[operand]) {
        ln_intp coordinates[LN_MAXDIMS];
        ln_iterator_coordinates(iter,position,coordinates);
        ln_array base=view_prototype(iter,operand);
        return ln_array_view(&base,1,&length,&iter->inner_stride[operand],
                             cell_address(iter,operand,coordinates),err);
    }
    const ln_dtype *target=iter->dtypes[operand];
    ln_intp count=iter->buffer_repeated[operand]?1:length;
    ln_array *buffer=ln_array_new(1,&count,target,0,iter->writeonly[operand],err);
    if(!buffer)return NULL;
    if(!iter->writeonly[operand] && transfer_chunk(iter,operand,position,count,buffer,0,NULL,err)<0) {
        ln_array_free(buffer);
        return NULL;
    }
    if(iter->readonly[operand]) {
        buffer->flags&=~LN_ARRAY_WRITEABLE;
        buffer->flags|=LN_ARRAY_READONLY_VIEW;
    }
    if(iter->buffer_repeated[operand]) {
        ln_intp zero=0;
        ln_array *view=ln_array_view(buffer,1,&length,&zero,buffer->data,err);
        ln_array_free(buffer);
        return view;
    }
    return buffer;
}

int ln_iterator_flush(const ln_iterator *iter,ln_array *const *buffers,
                      const ln_array *mask,ln_intp position,ln_intp length,ln_error *err)
{
    if(!length)return 0;
    ln_array *converted[LN_ITER_MAX_OPERANDS]={0},*updates[LN_ITER_MAX_OPERANDS]={0};
    ln_array *mask_snapshot=NULL;
    for(int i=0;mask && i<iter->count;i++)if(buffers[i] && iter->writemasked[i]) {
        /* Keep selection stable across validation and every destination write. */
        ln_array boolean_mask=*mask;
        boolean_mask.descr=ln_dtype_by_num(LN_BOOL);
        mask_snapshot=ln_array_copy_c(&boolean_mask,err);
        if(!mask_snapshot)return -1;
        break;
    }
    int result=0;
    /* Resolve every potentially failing cast before updating any operand. */
    for(int i=0;i<iter->count;i++)if(buffers[i]) {
        const ln_dtype *dtype=iter->operands[i]->descr;
        ln_array *chunk=buffers[i];
        if(chunk->descr==dtype) {
            updates[i]=chunk;
            continue;
        }
        ln_intp count=iter->scalar_reduction[i]?1:length;
        ln_array values=*chunk;
        values.dimensions[0]=count;
        converted[i]=ln_array_new(1,&count,dtype,0,0,err);
        const ln_array *where=iter->writemasked[i]?mask_snapshot:NULL;
        ln_array selected;
        if(where && count!=length) {
            selected=*where;
            selected.dimensions[0]=count;
            where=&selected;
        }
        if(!converted[i] || ln_array_copyto(converted[i],&values,where,1,LN_UNSAFE_CASTING,err)<0) {
            result=-1;
            break;
        }
        updates[i]=converted[i];
    }
    for(int i=0;result==0 && i<iter->count;i++)if(updates[i])
        result=transfer_chunk(iter,i,position,iter->scalar_reduction[i]?1:length,updates[i],1,
                              iter->writemasked[i]?mask_snapshot:NULL,err);
    for(int i=0;i<iter->count;i++)ln_array_free(converted[i]);
    ln_array_free(mask_snapshot);
    return result;
}
