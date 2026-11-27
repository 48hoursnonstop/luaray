#include "ln_busday.h"
#include "ln_datetime_strings.h"
#include "ln_order.h"

#include <stdint.h>
#include <stdio.h>
#include <string.h>

/* NumPy 2.5.5 datetime_busday.c. Wider intermediates keep signed date
 * differences and week products defined at the int64 boundaries. */
__extension__ typedef __int128 ln_day_span;

typedef struct ln_business_calendar {
    int weekmask[7];
    int workdays;
    const ln_array *holidays;
} ln_business_calendar;

static ln_array *day_error(ln_error *err,const char *message)
{
    if(err)snprintf(err->message,sizeof(err->message),"%s",message);
    return NULL;
}

static int64_t tick(const char *data)
{
    int64_t value;
    memcpy(&value,data,sizeof(value));
    return value;
}

static int weekday(int64_t day)
{
    return (int)((day%7+10)%7);
}

static ln_intp first_holiday(const ln_array *holiday,int64_t day)
{
    ln_intp lo=0,hi=holiday->dimensions[0];
    while(lo<hi) {
        ln_intp middle=lo+(hi-lo)/2;
        if(tick(holiday->data+middle*holiday->strides[0])<day)lo=middle+1;
        else hi=middle;
    }
    return lo;
}

static int business_day(const ln_business_calendar *cal,int64_t day)
{
    if(!cal->weekmask[weekday(day)])return 0;
    const ln_array *holidays=cal->holidays;
    ln_intp found=first_holiday(holidays,day);
    return found==holidays->dimensions[0] ||
        tick(holidays->data+found*holidays->strides[0])!=day;
}

static int advance_day(int64_t *day,int direction)
{
    if((direction>0 && *day==INT64_MAX) ||
            (direction<0 && *day==INT64_MIN+1))
        return 0;
    *day+=direction;
    return 1;
}

static int roll_to_workday(const ln_business_calendar *cal,int64_t *day,int direction)
{
    do {
        if(!advance_day(day,direction))return 0;
    } while(!business_day(cal,*day));
    return 1;
}

static const char *offset_date(const ln_business_calendar *cal,int64_t date,
                               int64_t offset,ln_busday_roll roll,int64_t *out)
{
    const char *overflow="business day offset exceeds the datetime64[D] range";
    if(date==LN_DATETIME_NAT) {
        if(roll==LN_BUSDAY_RAISE)return "cannot offset a NaT date with roll='raise'";
        *out=LN_DATETIME_NAT;
        return NULL;
    }
    if(!business_day(cal,date)) {
        if(roll==LN_BUSDAY_RAISE)return "cannot offset a non-business day with roll='raise'";
        if(roll==LN_BUSDAY_NAT) {
            *out=LN_DATETIME_NAT;
            return NULL;
        }
        int modified=roll==LN_BUSDAY_MODIFIEDFOLLOWING || roll==LN_BUSDAY_MODIFIEDPRECEDING;
        int direction=(roll==LN_BUSDAY_FOLLOWING || roll==LN_BUSDAY_MODIFIEDFOLLOWING)?1:-1;
        int64_t original=date;
        if(!roll_to_workday(cal,&date,direction))return overflow;
        if(modified) {
            const ln_datetime_meta days={LN_FR_D,1};
            ln_datetimestruct source,target;
            if(ln_datetime_value_to_struct(original,&days,&source,NULL)<0 ||
                    ln_datetime_value_to_struct(date,&days,&target,NULL)<0)return overflow;
            if(source.month!=target.month) {
                date=original;
                if(!roll_to_workday(cal,&date,-direction))return overflow;
            }
        }
    }
    if(offset) {
        const ln_array *holidays=cal->holidays;
        const int direction=offset>0?1:-1;
        ln_intp before=first_holiday(holidays,date);
        ln_day_span jump=(ln_day_span)date+(ln_day_span)(offset/cal->workdays)*7;
        if(jump<=INT64_MIN || jump>INT64_MAX)return overflow;
        date=(int64_t)jump;
        ln_intp after=first_holiday(holidays,date);
        /* A forward jump also crosses a holiday at its destination. */
        if(direction>0 && after<holidays->dimensions[0] &&
                tick(holidays->data+after*holidays->strides[0])==date)after++;
        ln_day_span remaining=(ln_day_span)(offset%cal->workdays)+after-before;
        while(remaining) {
            if(!roll_to_workday(cal,&date,direction))return overflow;
            remaining-=direction;
        }
    }
    *out=date;
    return NULL;
}

static ln_day_span count_between(const ln_business_calendar *cal,int64_t start,int64_t end)
{
    int reversed=start>end;
    if(reversed) {
        int64_t swap=start;
        start=end;
        end=swap;
    }
    ln_day_span span=(ln_day_span)end-start;
    ln_day_span count=(span/7)*cal->workdays;
    int day=weekday(start);
    for(int i=0;i<(int)(span%7);i++)
        count+=cal->weekmask[(day+i)%7];
    const ln_array *holidays=cal->holidays;
    count-=first_holiday(holidays,end)-first_holiday(holidays,start);
    if(reversed)
        count=-count+business_day(cal,start)-business_day(cal,end);
    return count;
}

static int is_day_dtype(const ln_array *array)
{
    if(!array || array->descr->type_num!=LN_DATETIME)return 0;
    const ln_datetime_meta *meta=ln_datetime_metadata(array->descr);
    return meta && meta->base==LN_FR_D && meta->num==1;
}

static ln_array *apply_calendar(const ln_array *first,const ln_array *second,
                                const ln_array *weekmask,const ln_array *holidays,
                                int use_offset,ln_busday_roll roll,ln_error *err)
{
    ln_dtype_num int64_type=sizeof(long)==sizeof(int64_t)?LN_LONG:LN_LONGLONG;
    if(!is_day_dtype(first) || !second ||
            (use_offset?(second->descr->elsize!=sizeof(int64_t) ||
                (second->descr->type_num!=int64_type &&
                 second->descr->type_num!=LN_LONGLONG)):!is_day_dtype(second)) ||
            !weekmask || weekmask->descr->type_num!=LN_BOOL || weekmask->nd!=1 ||
            weekmask->dimensions[0]!=7 || !is_day_dtype(holidays) || holidays->nd!=1)
        return day_error(err,"invalid business day operands");

    ln_business_calendar cal={.holidays=holidays};
    for(int i=0;i<7;i++) {
        cal.weekmask[i]=weekmask->data[i*weekmask->strides[0]]!=0;
        cal.workdays+=cal.weekmask[i];
    }
    if(!cal.workdays)return day_error(err,"weekmask has no business days");

    const ln_array *inputs[]={first,second};
    ln_intp shape[LN_MAXDIMS],strides[2][LN_MAXDIMS];
    int nd;
    if(ln_broadcast_shape(2,inputs,&nd,shape,err)<0)return NULL;
    for(int i=0;i<2;i++) {
        if(ln_broadcast_strides(nd,shape,inputs[i]->nd,inputs[i]->dimensions,
                inputs[i]->strides,"business day operands",strides[i],err)<0)return NULL;
    }
    const ln_intp *rows[]={strides[0],strides[1]};
    int order[LN_MAXDIMS];
    if(ln_keeporder_axes(nd,2,rows,order,err)<0)return NULL;
    const ln_dtype *dtype=use_offset?first->descr:
        ln_dtype_by_num(sizeof(ln_intp)==sizeof(long)?LN_LONG:LN_LONGLONG);
    ln_array *result=ln_array_new(nd,shape,dtype,0,0,err);
    if(!result)return NULL;
    ln_intp size=ln_array_size(result);
    if(size==0)return result;
    ln_intp stride=(ln_intp)dtype->elsize;
    for(int i=0;i<nd;i++) {
        int d=order[i];
        result->strides[d]=stride;
        stride*=shape[d];
    }
    ln_update_contiguous_flags(result);

    ln_intp coordinate[LN_MAXDIMS]={0};
    for(ln_intp i=0;i<size;i++) {
        ln_intp offset[2]={0,0};
        for(int d=0;d<nd;d++) {
            offset[0]+=coordinate[d]*strides[0][d];
            offset[1]+=coordinate[d]*strides[1][d];
        }
        int64_t a=tick(first->data+offset[0]),b=tick(second->data+offset[1]);
        char *destination=result->data+i*(ln_intp)dtype->elsize;
        const char *problem=NULL;
        if(use_offset) {
            int64_t value;
            problem=offset_date(&cal,a,b,roll,&value);
            if(!problem)memcpy(destination,&value,sizeof(value));
        } else if(a==LN_DATETIME_NAT || b==LN_DATETIME_NAT) {
            problem="cannot count business days with NaT";
        } else {
            ln_day_span count=count_between(&cal,a,b);
            if(count>INTPTR_MAX || count<INTPTR_MIN)
                problem="business day count exceeds native integer range";
            else {
                ln_intp value=(ln_intp)count;
                memcpy(destination,&value,sizeof(value));
            }
        }
        if(problem) {
            ln_array_free(result);
            return day_error(err,problem);
        }
        for(int j=0;j<nd;j++) {
            int axis=order[j];
            if(++coordinate[axis]<shape[axis])break;
            coordinate[axis]=0;
        }
    }
    return result;
}

ln_array *ln_busday_count(const ln_array *start,const ln_array *end,
                          const ln_array *weekmask,const ln_array *holidays,
                          ln_error *err)
{
    return apply_calendar(start,end,weekmask,holidays,0,LN_BUSDAY_RAISE,err);
}

ln_array *ln_busday_offset(const ln_array *dates,const ln_array *offsets,
                           const ln_array *weekmask,const ln_array *holidays,
                           ln_busday_roll roll,ln_error *err)
{
    if(roll<LN_BUSDAY_RAISE || roll>LN_BUSDAY_MODIFIEDPRECEDING)
        return day_error(err,"invalid business day roll rule");
    return apply_calendar(dates,offsets,weekmask,holidays,1,roll,err);
}
