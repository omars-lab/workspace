#!/usr/bin/env python
import traceback
import os 
import ipdb 
import urllib.parse
import json

from selenium import webdriver
from selenium.webdriver.common.by import By
from selenium.webdriver.chrome.options import Options
from selenium.webdriver.support import expected_conditions as EC
from selenium.webdriver.support.ui import WebDriverWait
from selenium.webdriver.common.keys import Keys
from selenium.webdriver.common.action_chains import ActionChains

# - [ ] Todo ... add python logging support, turn it into cron, and add more emails!

def email_set_to_url(emails, yahoo_src_folder="inbox"):
	emailsToUrl = [f"from:{email}" for email in emails]
	joint_emails = " OR ".join(emailsToUrl)
	email_keyword_query = urllib.parse.quote(f"({joint_emails}) in:{yahoo_src_folder}")
	url = f"https://mail.yahoo.com/d/search/keyword={email_keyword_query}"
	# url = 'https://mail.yahoo.com/d/search/keyword=from%253Acontact%2540veiled.com%2520in%253Ainbox'
	# https://mail.yahoo.com/d/search/keyword=(from%253Acontact%2540veiled.com%2520OR%2520from%253Areply%2540email-surprise.katespade.com)%2520in%253Ainbox?guccounter=1
	# https://mail.yahoo.com/d/search/keyword=%28from%3Acontact%40veiled.com%20OR%20from%3Areply%40email-surprise.katespade.com%29%20in%3Ainbox
	return url

def move_emails_from_url_to_folder(driver, yahoo_search_url, dst_yahoo_folder):
	# Assumptions ... we are already logged in / coookies are setup in the selenium session ...
	# When cookies are enabled ... I login directly ... I should have a login script ... to set things up ... and another script ... to do cleanup 
	
	driver.get(yahoo_search_url)
	wait = WebDriverWait(driver, 2)
	long_wait = WebDriverWait(driver, 120)

	try:
		# https://stackoverflow.com/questions/59130200/selenium-wait-until-element-is-present-visible-and-interactable
		empty_results = wait.until(EC.visibility_of_element_located((By.XPATH, "//*[contains(text(), 'Nothing to see here!')]")))
		print(empty_results.text)
		return False
	except Exception as e:
		print(e)
		print("Results not empty, continuing")

	# Add a skip if there are no messages ...

	# https://stackoverflow.com/questions/15930683/click-a-button-with-xpath-containing-partial-id-and-title-in-selenium-ide
	# https://www.selenium.dev/documentation/webdriver/elements/locators/
	# https://www.freeformatter.com/xpath-tester.html#before-output
	select25button = wait.until(EC.presence_of_element_located((By.XPATH, "//*[contains(@title, 'Check all messages, 0 messages checked')]")))
	select25button.click()

	# This is optional ... if there are less than 25, then the button does not pop up ...
	try:
		selectAllbutton = wait.until(EC.presence_of_element_located((By.PARTIAL_LINK_TEXT, "Select all ")))
		selectAllbutton.click()
	except Exception as e:
		print('Skipping excpeption', e)

	# See how many are selected ...
	# https://stackoverflow.com/questions/53527313/webdriverwait-on-finding-element-by-css-selector
	countSelected = wait.until(EC.presence_of_element_located((By.CSS_SELECTOR, "#announcedSelectionCount > span")))
	print(countSelected.text)

	# Kick off moving to the folder
	# https://www.selenium.dev/selenium/docs/api/py/webdriver/selenium.webdriver.common.action_chains.html
	# https://www.programcreek.com/python/example/97717/selenium.webdriver.common.keys.Keys.SHIFT
	# https://stackoverflow.com/questions/56691117/send-keys-shifttab-on-selenium-web-driver
	a = ActionChains(driver)
	a.key_down(Keys.SHIFT).send_keys('d').key_up(Keys.SHIFT)
	a.perform()

	## If there is only 1 entry, we can do double enter then 
	a2 = ActionChains(driver).send_keys(dst_yahoo_folder).send_keys(Keys.RETURN).send_keys(Keys.RETURN)
	a2.perform()

	# Wait for the confirmation that all were moved ...
	# https://stackoverflow.com/questions/3655549/xpath-containstext-some-string-doesnt-work-when-used-with-node-with-more
	# https://stackoverflow.com/questions/3655549/xpath-containstext-some-string-doesnt-work-when-used-with-node-with-more
	movingStatus = long_wait.until(EC.presence_of_element_located((By.XPATH, "//*[contains(text(), 'conversations moved to')]")))
	print(movingStatus.text)

	# ipdb.set_trace()
	return True

# Debugging ...
# https://www.urlencoder.io/python/
# https://www.analyticsmania.com/post/how-to-pause-javascript-and-inspect-an-element-that-quickly-disappears/#:~:text=On%20Windows%2C%20you%20can%20press,is%20called%20%E2%80%9CDisable%20JavaScript%E2%80%9D.
# https://stackoverflow.com/questions/17931571/freeze-screen-in-chrome-debugger-devtools-panel-for-popover-inspection

options = Options()
# To hide browser ...
# options.add_argument("--headless=new")
options.page_load_strategy = 'normal'
# https://stackoverflow.com/questions/15058462/how-to-save-and-load-cookies-using-python-selenium-webdriver
options.add_argument("user-data-dir=selenium")
driver = webdriver.Chrome(options=options)

# Which senders go to which Yahoo folder. The list is personal, so it lives outside the
# repo: yahoo-mail-rules.json in WORKSPACE_LOCAL_DIR (the iCloud folder for local-only files),
# or the path in YAHOO_MAIL_RULES. Its shape is
# {"<folder>": [["<sender>", ...], ...]}; each inner list is one search.
local_dir = os.environ.get("WORKSPACE_LOCAL_DIR", os.path.expanduser(
	"~/Library/Mobile Documents/com~apple~CloudDocs/CloudDesktop/data/workspace"))
rules_path = os.path.expanduser(os.environ.get("YAHOO_MAIL_RULES", os.path.join(local_dir, "yahoo-mail-rules.json")))
if not os.path.exists(rules_path):
	driver.quit()
	raise SystemExit(f"ev=rules_missing path={rules_path} msg=\"create it; see the comment above\"")
with open(rules_path) as f:
	folder_moving_rules = json.load(f)

yahoo_src_folder = "inbox"
for yahoo_dest_folder, email_set_chunks in folder_moving_rules.items():
	for email_set in email_set_chunks:
		url = email_set_to_url(email_set, yahoo_src_folder)
		print(f"Moving from[{yahoo_src_folder}] to[{yahoo_dest_folder}] for URL[{url}]")
		try: 
			move_emails_from_url_to_folder(driver, url, yahoo_dest_folder)
		except Exception as e:
			print(f"Failed to move from[{yahoo_src_folder}] to[{yahoo_dest_folder}] for URL[{url}]")
			print(traceback.format_exc())

driver.quit()