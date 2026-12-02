-- Every promotion group's weighting factors must sum to 1.
select promotion_group_key, sum(weighting_factor) as total_weight
from {{ ref('bridge_promotion_group') }}
group by promotion_group_key
having abs(sum(weighting_factor) - 1) > 1e-9
