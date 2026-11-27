#include "ln_iterator.h"

#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void)
{
    ln_error error={0};
    const ln_dtype *dtype=ln_dtype_by_num(sizeof(long)==sizeof(int64_t)?LN_LONG:LN_LONGLONG);
    const ln_intp shape[]={2,3};
    const int64_t values[]={0,1,2,3,4,5};
    ln_array *array=ln_array_new(2,shape,dtype,0,0,&error);
    assert(array);
    memcpy(array->data,values,sizeof values);
    const ln_intp reverse_strides[]={3*sizeof(int64_t),-(ln_intp)sizeof(int64_t)};
    ln_array *reversed=ln_array_view(array,2,shape,reverse_strides,
                                    array->data+2*sizeof(int64_t),&error);
    assert(reversed);
    const ln_array *operands[]={reversed,array};
    unsigned permissions[]={LN_ITER_READONLY,LN_ITER_READONLY};
    ln_iterator iter={0};
    ln_iterator_request request={.order='K',.flags=LN_ITER_EXTERNAL_LOOP,.nd=-1};
    assert(ln_iterator_initialize(&iter,1,operands,permissions,&request,&error)==0);
    assert(iter.size==6 && iter.loop_nd==1 && iter.loop_shape[0]==6 && iter.reversed[1]);
    ln_intp coordinates[LN_MAXDIMS];
    ln_iterator_coordinates(&iter,0,coordinates);
    assert(coordinates[0]==0 && coordinates[1]==2);
    ln_array *block=ln_iterator_view(&iter,0,coordinates,&error);
    assert(block && block->strides[0]==sizeof(int64_t) && !memcmp(block->data,values,sizeof values));
    assert(!(block->flags & LN_ARRAY_WRITEABLE));
    assert(ln_array_setflags(block,1,-1,&error)<0);
    ln_iterator_destroy(&iter);

    ln_iterator paired={0};
    request.flags=LN_ITER_MULTI_INDEX;
    assert(ln_iterator_initialize(&paired,2,operands,permissions,&request,&error)==0);
    assert(paired.loop_nd==2 && !paired.reversed[1]);
    ln_iterator_coordinates(&paired,4,coordinates);
    assert(coordinates[0]==1 && coordinates[1]==1);
    assert(ln_iterator_position(&paired,coordinates)==4);
    ln_iterator_destroy(&paired);

    ln_iterator rejected={0};
    permissions[1]=LN_ITER_READWRITE|LN_ITER_READONLY;
    request.flags=0;
    assert(ln_iterator_initialize(&rejected,2,operands,permissions,&request,&error)<0);
    ln_iterator_destroy(&rejected);
    assert(!ln_array_setflags(array,1,-1,&error));
    ln_array_free(reversed);
    ln_array_free(array);
    int64_t last;
    memcpy(&last,block->data+5*sizeof last,sizeof last);
    assert(last==5);
    ln_array_free(block);
    puts("Native ndarray iterator regression passed");
    return 0;
}
