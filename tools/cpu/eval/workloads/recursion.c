/* recursion.c — cpu-v2-spec 5.4 evaluation: RAS recovery under deep recursion.
 * CASE 0: quicksort plus recursive binary-tree traversal.
 * CASE 1: random-tree recursion with data-dependent calls after each return;
 * a large lookup table delays branches and lengthens wrong paths.
 * Pure compute, freestanding; built and run like render.c.
 */
#include <stdint.h>

extern void start_time(void);
extern void stop_time(void);

#define NODES 1024
#define TABLE_WORDS 16384

struct node {
    uint32_t value;
    struct node *left;
    struct node *right;
};

static struct node nodes[NODES];
static uint32_t table[TABLE_WORDS];
static uint32_t data[NODES];
static uint32_t random_state = 0x2f6e2b1u;
volatile uint32_t result;

static uint32_t next_random(void)
{
    random_state ^= random_state << 13;
    random_state ^= random_state >> 17;
    random_state ^= random_state << 5;
    return random_state;
}

static void build(void)
{
    for (uint32_t idx = 0; idx < TABLE_WORDS; idx++)
        table[idx] = next_random();
    for (uint32_t idx = 0; idx < NODES; idx++) {
        nodes[idx].value = next_random();
        data[idx] = next_random();
    }
    for (uint32_t idx = 1; idx < NODES; idx++) {
        struct node *parent = &nodes[0];
        for (;;) {
            struct node **child = nodes[idx].value < parent->value ?
                &parent->left : &parent->right;
            if (!*child) {
                *child = &nodes[idx];
                break;
            }
            parent = *child;
        }
    }
}

#if CASE == 0
static __attribute__((noinline, noclone)) void quicksort(uint32_t *base, int32_t low,
                                                         int32_t high)
{
    if (low >= high)
        return;
    uint32_t pivot = base[(low + high) / 2];
    int32_t left = low;
    int32_t right = high;
    while (left <= right) {
        while (base[left] < pivot)
            left++;
        while (base[right] > pivot)
            right--;
        if (left <= right) {
            uint32_t swap = base[left];
            base[left++] = base[right];
            base[right--] = swap;
        }
    }
    quicksort(base, low, right);
    quicksort(base, left, high);
}

static __attribute__((noinline, noclone)) uint32_t traverse(const struct node *tree)
{
    if (!tree)
        return 1;
    uint32_t sum = traverse(tree->left) * 3 + tree->value;
    return sum ^ traverse(tree->right);
}

static uint32_t run(void)
{
    quicksort(data, 0, NODES - 1);
    return traverse(nodes) ^ data[NODES / 2];
}
#else
static __attribute__((noinline, noclone)) uint32_t walk(const struct node *tree, uint32_t hash)
{
    if (!tree)
        return table[hash % TABLE_WORDS];
    uint32_t value = hash * 0x9e3779b1u + tree->value;
    uint32_t sum = walk(value & 0x100 ? tree->left : tree->right, value);
    /* The loaded value selects whether this frame returns or calls again. */
    if (table[(sum ^ tree->value) % TABLE_WORDS] & 1)
        sum += walk(value & 0x100 ? tree->right : tree->left, sum);
    if (table[(sum >> 7) % TABLE_WORDS] & 2)
        sum ^= value;
    return sum + tree->value;
}

static uint32_t run(void)
{
    uint32_t sum = 0;
    for (uint32_t pass = 0; pass < 40; pass++)
        sum += walk(nodes, sum + pass);
    return sum;
}
#endif

int main(void)
{
    build();
    start_time();
    result = run();
    stop_time();
    return 0;
}
