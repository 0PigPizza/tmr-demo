#include <stdint.h>
#include "os_config.h"

#define REG(offset) (*(volatile uint32_t *)(TMR_BASE + (offset)))

static void put(uint32_t c) {
  while (*uart_out != 0u) { }
  *uart_out = (unsigned char)c;
}
static void text(const char *s) { while (*s) { put((unsigned char)*s); ++s; } }
static void token_text(const uint32_t *s) { while (*s) { put(*s); ++s; } }
static void hex(uint32_t n) {
  unsigned i;
  for (i=0; i<8u; ++i) put("0123456789abcdef"[(n >> (28u-i*4u)) & 15u]);
}
static void number(uint32_t n) {
  static const uint32_t powers[] = {1000000000u,100000000u,10000000u,1000000u,
    100000u,10000u,1000u,100u,10u,1u};
  unsigned i, digit, started=0;
  for (i=0; i<10u; ++i) {
    digit=0;
    while(n>=powers[i]) { n-=powers[i]; ++digit; }
    if(digit || started || i==9u) { put((char)('0'+digit)); started=1; }
  }
}
static int equal(const uint32_t *a, const char *b) {
  while(*a && *a==(unsigned char)*b) { ++a; ++b; }
  return *a==(unsigned char)*b;
}
static int parse(const uint32_t *s, unsigned base, uint32_t *value) {
  uint32_t n=0; unsigned len=0, d;
  while(*s) {
    if(*s>='0' && *s<='9') d=(unsigned)(*s-'0');
    else if(*s>='a' && *s<='f') d=(unsigned)(*s-'a')+10u;
    else if(*s>='A' && *s<='F') d=(unsigned)(*s-'A')+10u;
    else return 0;
    if(d>=base || ++len>(base==16u ? 8u : 9u)) return 0;
    n=base==16u ? (n<<4)+d : (n<<3)+(n<<1)+d;
    ++s;
  }
  if(!len) return 0;
  *value=n; return 1;
}
// RV32I has no multiply/divide instructions. These algorithms use only
// unsigned shifts/adds/subtracts; signed results use explicit two's complement.
static uint32_t multiply(uint32_t a, uint32_t b) {
  uint32_t result=0;
  while(b) { if(b&1u) result+=a; a<<=1; b>>=1; }
  return result;
}
static uint32_t divide(uint32_t a, uint32_t b) {
  uint32_t negative=(a^b)>>31, q=0, r=0; unsigned i;
  if(a>>31) a=0u-a;
  if(b>>31) b=0u-b;
  for(i=0; i<32u; ++i) {
    r=(r<<1)|(a>>31); a<<=1; q<<=1;
    if(r>=b) { r-=b; q|=1u; }
  }
  return negative ? 0u-q : q;
}
static void info(void) {
  text("{\"type\":\"ready\",\"protocol\":2,\"firmware\":\"tmr-lab-c-v2\",\"cores\":3,\"bits\":32,\"injection\":\"result-bus-before-voter\",\"byte_ack\":true}\n");
}
static void error(uint32_t id, const char *message) {
  text("{\"type\":\"error\",\"id\":"); number(id);
  text(",\"error\":\""); text(message); text("\"}\n");
}
static void bad_command(uint32_t id, uint32_t **words, unsigned count) {
  unsigned i,j,c;
  text("{\"type\":\"error\",\"id\":"); number(id);
  text(",\"error\":\"invalid_command\",\"token_count\":"); number(count);
  text(",\"tokens_hex\":[");
  for(i=0;i<count;++i) {
    if(i) put(',');
    put('"');
    for(j=0;j<40u && words[i][j];++j) {
      c=(unsigned char)words[i][j];
      put("0123456789abcdef"[c>>4]); put("0123456789abcdef"[c&15u]);
    }
    put('"');
  }
  text("]}\n");
}
static void command(uint32_t *line) {
  uint32_t *words[8]; unsigned count=0;
  uint32_t id=0,a,b,lanes,bit,result,status; const uint32_t *op;
  while(*line && count<8u) {
    while(*line==' ') ++line;
    if(!*line) break;
    words[count++]=line;
    while(*line && *line!=' ') ++line;
    if(*line) *line++='\0';
  }
  if(count==1u && equal(words[0],"INFO")) { info(); return; }
  if(count==1u && equal(words[0],"RESET")) {
    REG(0u)=0x80000000u; REG(4u)=0u;
    text("{\"type\":\"cleared\"}\n"); return;
  }
  if(count>1u) { if(!parse(words[1],10u,&id)) id=0; }
  if(count!=7u || !equal(words[0],"CALC") ||
     !parse(words[1],10u,&id) || !parse(words[3],16u,&a) ||
     !parse(words[4],16u,&b) || !parse(words[5],10u,&lanes) ||
     !parse(words[6],10u,&bit) || lanes>7u || bit>31u) {
    bad_command(id,words,count); return;
  }
  op=words[2];
  if(equal(op,"add")) result=a+b;
  else if(equal(op,"sub")) result=a-b;
  else if(equal(op,"mul")) result=multiply(a,b);
  else if(equal(op,"div")) {
    if(!b) { error(id,"division_by_zero"); return; }
    result=divide(a,b);
  } else { error(id,"invalid_operation"); return; }
  REG(4u)=1u<<bit;
  REG(0u)=lanes;
  REG(8u)=result;
  REG(0u)=0u; // Fault exists only on this result-store transaction.
  status=REG(28u);
  *leds=(unsigned char)(~(status & 7u) & 63u);
  text("{\"type\":\"result\",\"id\":"); number(id);
  text(",\"op\":\""); token_text(op); text("\",\"computed\":\""); hex(result);
  text("\",\"lanes\":[\""); hex(REG(16u)); text("\",\""); hex(REG(20u));
  text("\",\""); hex(REG(24u)); text("\"],\"voted\":\""); hex(REG(12u));
  text("\",\"fault_lanes\":"); number(lanes); text(",\"bit\":"); number(bit);
  text(",\"disagreement\":"); number(status&7u);
  text(",\"valid\":"); number((status>>3)&1u);
  text(",\"samples\":"); number(REG(32u)); text("}\n");
}
void run(void) {
  // Keep parser storage word-wide on this RV32I core. Only the actual UART
  // and LED registers require byte stores; stack and text tokens use SW/LW.
  uint32_t line[128]; unsigned length=0, overflow=0; uint32_t c;
  REG(0u)=0x80000000u; REG(4u)=0u;
  info();
  for(;;) {
    c=*uart_in;
    if(!c) continue;
    // Explicit flow control for the peripheral's one-byte receive buffer.
    // Host sends the next character only after verifying this byte echo.
    put('@'); put("0123456789abcdef"[c>>4]);
    put("0123456789abcdef"[c&15u]); put('\n');
    if(c=='\r') continue;
    if(c=='\n') {
      line[length]='\0';
      if(overflow) error(0u,"line_too_long");
      else command(line);
      length=0; overflow=0;
    } else if(length<128u-1u) line[length++]=c;
    else overflow=1;
  }
}
