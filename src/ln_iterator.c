#include "ln_iterator.h"
#include "ln_order.h"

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
                           unsigned permissions,ln_error *err)
{
    unsigned access=permissions & (LN_ITER_READONLY|LN_ITER_READWRITE|LN_ITER_WRITEONLY);
    if(access!=LN_ITER_READONLY && access!=LN_ITER_READWRITE && access!=LN_ITER_WRITEONLY)
        return iterator_error(err,"each iterator operand requires exactly one access mode");
    int writable=access!=LN_ITER_READONLY;
    if(writable && !(operand->flags & LN_ARRAY_WRITEABLE))
        return iterator_error(err,"writable iterator operand requires a writable array");
    if((permissions & LN_ITER_ALIGNED) && !(operand->flags & LN_ARRAY_ALIGNED))
        return iterator_error(err,"aligned iterator operand requires aligned storage");
    if((permissions & LN_ITER_NO_BROADCAST) && operand->nd!=iter->nd)
        return iterator_error(err,"iterator operand may not broadcast");
    for(int axis=0;axis<iter->nd;axis++) {
        int local_axis=axis+operand->nd-iter->nd;
        ln_intp length=local_axis<0?1:operand->dimensions[local_axis];
        if(length!=iter->shape[axis]) {
            if(permissions & LN_ITER_NO_BROADCAST)
                return iterator_error(err,"iterator operand may not broadcast");
            if(writable && (!(iter->flags & LN_ITER_REDUCE_OK) || access==LN_ITER_WRITEONLY))
                return iterator_error(err,"broadcast writable operands require readwrite and reduce_ok");
        }
        if(length!=1)iter->strides[index][axis]=operand->strides[local_axis];
    }
    ln_array *view=ln_array_view(operand,operand->nd,operand->dimensions,operand->strides,operand->data,err);
    if(!view)return -1;
    if(!writable) {
        view->flags&=~LN_ARRAY_WRITEABLE;
        view->flags|=LN_ARRAY_READONLY_VIEW;
    }
    iter->operands[index]=view;
    return 0;
}

static int plan_axes(ln_iterator *iter,const ln_array *const *operands,char order,ln_error *err)
{
    if(order=='A') {
        order='F';
        for(int i=0;i<iter->count;i++) {
            if(!(operands[i]->flags & LN_ARRAY_F_CONTIGUOUS)) {order='C';break;}
        }
    }
    if(order=='K') {
        const ln_intp *rows[LN_ITER_MAX_OPERANDS];
        for(int i=0;i<iter->count;i++)rows[i]=iter->strides[i];
        if(ln_keeporder_axes(iter->nd,iter->count,rows,iter->axes,err)<0)return -1;
        for(int axis=0;axis<iter->nd;axis++) {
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

static int can_coalesce(ln_iter_wide a,ln_intp n,ln_iter_wide b,ln_intp m)
{
    return (n==1 && a==0) || (m==1 && b==0) || a*n==b;
}

static void plan_loops(ln_iterator *iter)
{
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
            iter->loop_shape[iter->loop_nd-1]=merged;
            for(int i=0;i<stride_count;i++)if(!previous[i])previous[i]=strides[i];
        } else {
            iter->loop_shape[iter->loop_nd++]=length;
            memcpy(previous,strides,(size_t)stride_count*sizeof *strides);
        }
        if(iter->loop_nd==1)for(int i=0;i<iter->count;i++)iter->inner_stride[i]=(ln_intp)previous[i];
    }
}

int ln_iterator_initialize(ln_iterator *iter,int count,const ln_array *const *operands,
                           const unsigned *permissions,char order,unsigned flags,ln_error *err)
{
    unsigned indices=flags & (LN_ITER_C_INDEX|LN_ITER_F_INDEX);
    if(count<1 || count>LN_ITER_MAX_OPERANDS || !operands || !permissions)
        return iterator_error(err,"invalid iterator operand count");
    if(!order || !strchr("CAFK",order))return iterator_error(err,"invalid iterator order");
    for(int i=0;i<count;i++)if(!operands[i])return iterator_error(err,"missing iterator operand");
    if(indices==(LN_ITER_C_INDEX|LN_ITER_F_INDEX))
        return iterator_error(err,"c_index and f_index cannot be combined");
    if((flags & LN_ITER_EXTERNAL_LOOP) && (indices || (flags & LN_ITER_MULTI_INDEX)))
        return iterator_error(err,"external_loop cannot track indices");
    iter->count=count;
    iter->flags=flags;
    if(ln_broadcast_shape(count,operands,&iter->nd,iter->shape,err)<0)return -1;
    iter->size=1;
    for(int d=0;d<iter->nd;d++)iter->size*=iter->shape[d];
    if(!iter->size && !(flags & LN_ITER_ZEROSIZE_OK))
        return iterator_error(err,"zero-sized iteration requires zerosize_ok");
    for(int i=0;i<count;i++)if(prepare_operand(iter,i,operands[i],permissions[i],err)<0)return -1;
    if(plan_axes(iter,operands,order,err)<0)return -1;
    plan_loops(iter);
    return 0;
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

ln_array *ln_iterator_view(const ln_iterator *iter,int operand,
                           const ln_intp *coordinates,ln_error *err)
{
    const ln_array *source=iter->operands[operand];
    ln_iter_wide offset=0;
    for(int axis=0;axis<iter->nd;axis++)
        offset+=(ln_iter_wide)coordinates[axis]*iter->strides[operand][axis];
    char *data=source->data+(ln_intp)offset;
    if(iter->flags & LN_ITER_EXTERNAL_LOOP) {
        ln_intp length=iter->loop_nd?iter->loop_shape[0]:1;
        return ln_array_view(source,1,&length,&iter->inner_stride[operand],data,err);
    }
    return ln_array_view(source,0,NULL,NULL,data,err);
}
