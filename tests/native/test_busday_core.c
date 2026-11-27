#include "ln_busday.h"
#include "ln_datetime.h"

#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void)
{
    ln_error err={0};
    const ln_dtype *days=ln_datetime_parse_dtype("datetime64[D]",&err);
    const ln_intp seven=7,two=2,zero=0;
    assert(days);
    ln_array *mask=ln_array_new(1,&seven,ln_dtype_by_num(LN_BOOL),0,0,&err);
    ln_array *holidays=ln_array_new(1,&two,days,0,0,&err);
    ln_array *a=ln_array_new(0,NULL,days,0,0,&err);
    ln_array *b=ln_array_new(1,&two,days,0,0,&err);
    assert(mask && holidays && a && b);
    const unsigned char weekdays[]={1,1,1,1,1,0,0};
    const int64_t dates[]={1,4};
    int64_t first=0;
    const int64_t last[]={7,-7};
    memcpy(mask->data,weekdays,sizeof weekdays);
    memcpy(holidays->data,dates,sizeof dates);
    memcpy(a->data,&first,sizeof first);
    memcpy(b->data,last,sizeof last);
    ln_array *count=ln_busday_count(a,b,mask,holidays,&err);
    assert(count && ln_array_size(count)==2);
    ln_intp actual[2];
    memcpy(actual,count->data,sizeof actual);
    assert(actual[0]==3 && actual[1]==-5);
    ln_array_free(count);

    int64_t extreme[2]={INT64_MIN+1,INT64_MAX};
    memcpy(a->data,&extreme[0],sizeof first);
    memcpy(b->data,extreme,sizeof extreme);
    memset(mask->data,1,(size_t)seven);
    ln_array *none=ln_array_new(1,&zero,days,0,0,&err);
    assert(none);
    assert(!ln_busday_count(a,b,mask,none,&err));
    assert(strstr(err.message,"native integer range"));
    first=INT64_MIN;
    memcpy(a->data,&first,sizeof first);
    assert(!ln_busday_count(a,b,mask,none,&err));
    assert(strstr(err.message,"NaT"));

    const ln_dtype *int64=ln_dtype_by_num(sizeof(long)==sizeof(int64_t)?LN_LONG:LN_LONGLONG);
    ln_array *offsets=ln_array_new(1,&two,int64,0,0,&err);
    assert(offsets);
    const int64_t steps[]={1,-1};
    memcpy(offsets->data,steps,sizeof steps);
    first=0;
    memcpy(a->data,&first,sizeof first);
    memcpy(mask->data,weekdays,sizeof weekdays);
    ln_array *shifted=ln_busday_offset(a,offsets,mask,holidays,LN_BUSDAY_RAISE,&err);
    assert(shifted && shifted->descr==days && ln_array_size(shifted)==2);
    int64_t shifted_days[2];
    memcpy(shifted_days,shifted->data,sizeof shifted_days);
    assert(shifted_days[0]==5 && shifted_days[1]==-1);
    ln_array_free(shifted);

    memset(mask->data,1,(size_t)seven);
    memcpy(offsets->data,&extreme[1],sizeof first);
    shifted=ln_busday_offset(a,offsets,mask,none,LN_BUSDAY_RAISE,&err);
    assert(shifted);
    memcpy(shifted_days,shifted->data,sizeof shifted_days);
    assert(shifted_days[0]==INT64_MAX && shifted_days[1]==-1);
    ln_array_free(shifted);
    first=1;
    memcpy(a->data,&first,sizeof first);
    assert(!ln_busday_offset(a,offsets,mask,none,LN_BUSDAY_RAISE,&err));
    assert(strstr(err.message,"datetime64[D] range"));
    memcpy(a->data,&extreme[0],sizeof first);
    memcpy(offsets->data,steps,sizeof steps);
    assert(!ln_busday_offset(a,offsets,mask,none,LN_BUSDAY_PRECEDING,&err));
    assert(strstr(err.message,"datetime64[D] range"));

    ln_array_free(offsets);
    ln_array_free(none);
    ln_array_free(b);
    ln_array_free(a);
    ln_array_free(holidays);
    ln_array_free(mask);
    puts("Native business day count regression passed");
    return 0;
}
